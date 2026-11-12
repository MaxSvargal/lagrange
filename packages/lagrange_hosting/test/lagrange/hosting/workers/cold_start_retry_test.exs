defmodule Lagrange.Hosting.Workers.ColdStartRetryTest do
  @moduledoc "A visitor's start waits its turn and, failing for the host, is retried (`sandbox/FR-313`)."
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.StartGate
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  setup do
    {:ok, stack: Mechanism.install(:healthy, stack: :recording)}
  end

  @tag scenario: "sandbox/FR-313/S5"
  test "a visitor's start that fails for the host stays starting and retries", %{stack: stack} do
    record = stopped(stack)
    Mechanism.fail_next(:start, :mechanism_error)

    assert {:error, _reason} = wake(record, attempt: 1)
    assert reload(record).state == :starting

    assert :ok = wake(record, attempt: 2)
    assert reload(record).state == :running
  end

  @tag scenario: "sandbox/FR-313/S5"
  test "a visitor's start that fails for the host on its last attempt is left failed",
       %{stack: stack} do
    record = stopped(stack)
    Mechanism.fail_next(:start, :mechanism_error)

    assert :ok = wake(record, attempt: 5)
    assert %{state: :failed, failure_reason: :mechanism_error} = reload(record)
  end

  @tag scenario: "sandbox/FR-313/S3"
  test "a visitor's start on a node with every slot taken snoozes and leaves the record",
       %{stack: stack} do
    record = stopped(stack)
    start_supervised!({StartGate, limit: 1, wait_ms: 0})
    test = self()

    spawn_link(fn ->
      StartGate.run(1, :sandbox, fn ->
        send(test, :holding)
        receive do: (:release -> :ok)
      end)
    end)

    assert_receive :holding
    assert {:snooze, _seconds} = wake(record, attempt: 1)
    assert reload(record).state == :stopped
  end

  defp wake(record, opts) do
    {:ok, job} = ColdStartWorker.request(record.environment_ref)
    perform_job(ColdStartWorker, job.args, [priority: 1, max_attempts: job.max_attempts] ++ opts)
  end

  defp stopped(stack) do
    tenant = Tenancy.active_tenant()

    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "site"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "live",
          target_stack: :elixir,
          template_name: "elixir",
          purpose: :production
        },
        action: :create,
        authorize?: false
      )

    record =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: tenant.id,
          environment_ref: environment.id,
          template_ref: "conformance-template",
          mechanism: stack
        },
        authorize?: false
      )
      |> Ash.create!()
      |> Ash.update!(%{}, action: :mark_stopped, authorize?: false)

    Mechanism.set_status(record, :stopped)
    record
  end

  defp reload(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false)
end
