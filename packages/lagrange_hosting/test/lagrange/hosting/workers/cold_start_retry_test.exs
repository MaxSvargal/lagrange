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
    assert %{state: :starting, failure_reason: nil, failure_detail: nil} = reload(record)

    assert :ok = wake(record, attempt: 2)
    assert reload(record).state == :running
  end

  @tag scenario: "sandbox/FR-313/S5"
  test "a visitor's start that fails for the tenant ends at once", %{stack: stack} do
    record = stopped(stack)
    Mechanism.fail_next(:start, :template_missing)

    assert :ok = wake(record, attempt: 1)
    assert %{state: :failed, failure_reason: :template_missing} = reload(record)
  end

  @tag scenario: "sandbox/FR-313/S5"
  test "a warm start that fails for the host is not retried", %{stack: stack} do
    record = stopped(stack)
    Mechanism.fail_next(:start, :mechanism_error)
    {:ok, job} = ColdStartWorker.request(record.environment_ref, priority: 2)

    assert :ok =
             perform_job(ColdStartWorker, job.args,
               priority: 2,
               attempt: 1,
               max_attempts: job.max_attempts
             )

    assert %{state: :failed, failure_reason: :mechanism_error} = reload(record)
  end

  @tag scenario: "sandbox/FR-313/S5"
  test "an owed relaunch beside a visitor's start keeps its own attempts", %{stack: stack} do
    record = stopped(stack)
    {:ok, visitor} = ColdStartWorker.request(record.environment_ref, visitor: true)
    {:ok, owed} = ColdStartWorker.request(record.environment_ref, owed: true, priority: 3)

    assert owed.id != visitor.id
    assert {visitor.max_attempts, owed.max_attempts} == {5, 20}
  end

  @tag scenario: "sandbox/FR-313/S5"
  test "a visitor's start that fails for the host on its last attempt is left failed",
       %{stack: stack} do
    record = stopped(stack)
    Mechanism.fail_next(:start, :mechanism_error)

    assert :ok = wake(record, attempt: 5)
    assert %{state: :failed, failure_reason: :mechanism_error} = reload(record)
  end

  @tag scenario: "sandbox/FR-313/S3/visitor-start-snoozes"
  test "a visitor's start on a node with every slot taken snoozes and leaves the record",
       %{stack: stack} do
    record = stopped(stack)
    start_supervised!({StartGate, limit: 1, wait_ms: 0})
    test = self()

    holder =
      spawn(fn ->
        StartGate.run(%Oban.Job{priority: 1, inserted_at: DateTime.utc_now()}, :sandbox, fn ->
          send(test, :holding)
          receive do: (:release -> :ok)
        end)
      end)

    on_exit(fn -> Process.exit(holder, :kill) end)

    assert_receive :holding
    assert {:snooze, _seconds} = wake(record, attempt: 1)
    assert reload(record).state == :stopped
  end

  @tag scenario: "sandbox/FR-313/S4/visitor-start-after-queueing"
  test "a visitor's start held back by the memory floor starts once queued 5 minutes",
       %{stack: stack} do
    record = stopped(stack)

    start_supervised!({StartGate, limit: 3, memory_floor_mb: 2_048, available_mb: fn -> 512 end})

    assert {:snooze, _seconds} = wake(record, attempt: 1)
    assert reload(record).state == :stopped

    assert :ok = wake(record, attempt: 1, ago_s: 301)
    assert reload(record).state == :running
  end

  defp wake(record, opts) do
    {:ok, job} = ColdStartWorker.request(record.environment_ref, visitor: true)
    {ago_s, opts} = Keyword.pop(opts, :ago_s, 0)

    built =
      build_job(ColdStartWorker, job.args, [priority: 1, max_attempts: job.max_attempts] ++ opts)

    perform_job(%{built | inserted_at: DateTime.add(built.inserted_at, -ago_s)}, [])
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
