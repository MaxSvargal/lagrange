defmodule Lagrange.Hosting.BootRecoveryAlwaysRunningTest do
  @moduledoc """
  An `:always_running` environment whose row reads `stopped` owes a running
  sandbox. Switching to `:always_running` starts it, and boot recovery starts
  one left stopped before that; an `:on_demand` one stays stopped until a
  request wakes it.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Hosting.BootRecovery
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  setup do
    {:ok, stack: Mechanism.install(:healthy, stack: :recording)}
  end

  @tag subject: "Lagrange.Hosting.BootRecovery/always-running-stopped-is-started"
  test "an always_running sandbox recorded stopped is started again", %{stack: stack} do
    kept_up = stopped(stack, environment(:pro))
    idle = stopped(stack, environment(:free))
    Mechanism.set_status(kept_up, :stopped)
    Mechanism.set_status(idle, :stopped)

    assert %{recovered: 1} = BootRecovery.run()

    assert reload(idle).state == :stopped
    assert reload(kept_up).state == :starting

    assert [job] = all_enqueued(worker: ColdStartWorker)
    assert job.args["environment_id"] == kept_up.environment_ref
    assert job.args["owed"] == true
  end

  @tag subject: "Lagrange.Hosting.Changes.DeriveAvailability/always-running-starts-stopped"
  test "switching a stopped environment to always_running starts its sandbox",
       %{stack: stack} do
    environment = environment(:free)
    record = stopped(stack, environment)
    Mechanism.set_status(record, :stopped)
    set_plan!(environment.owner_ref, :pro)

    kept_up = Ash.update!(environment, %{}, action: :rederive_availability, authorize?: false)
    assert kept_up.availability_mode == :always_running

    assert [job] = all_enqueued(worker: ColdStartWorker)
    assert job.args["environment_id"] == environment.id
    assert :ok = perform_job(ColdStartWorker, job.args)
    assert reload(record).state == :running
  end

  defp environment(plan) do
    tenant = Tenancy.active_tenant()
    set_plan!(tenant.id, plan)

    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "site"},
        action: :create,
        authorize?: false
      )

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
  end

  defp stopped(stack, environment) do
    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: Ash.UUID.generate(),
        owner_ref: environment.owner_ref,
        environment_ref: environment.id,
        template_ref: "conformance-template",
        mechanism: stack
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.update!(%{}, action: :mark_stopped, authorize?: false)
  end

  defp set_plan!(tenant_id, plan) do
    Lagrange.Platform.TestRepo.query!("UPDATE tenants SET plan = $1 WHERE id = $2", [
      to_string(plan),
      Ecto.UUID.dump!(tenant_id)
    ])
  end

  defp reload(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false)
end
