defmodule Lagrange.Engine.SweepCostTest do
  # Sync: node_global -- a pass reads every tenant's rows, so a run another test
  # committed outside its sandbox would change the count.
  use Lagrange.Engine.Test.DataCase, async: false

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.StageLease
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Test.Triggers
  alias Lagrange.Engine.Workers.RunReconcileWorker
  alias Lagrange.Platform.TestRepo

  @idle_tenants 50
  @lapsed_stage "Lagrange.Engine.Run.AshOban.Worker.LapsedStage"
  @schedulers [
    Lagrange.Engine.Run.AshOban.Scheduler.Abandoned,
    Lagrange.Engine.Run.AshOban.Scheduler.Stranded,
    Lagrange.Engine.Run.AshOban.Scheduler.LapsedStage,
    Lagrange.Engine.Gate.AshOban.Scheduler.Expire
  ]

  @tag scenario: "engine/FR-546/S1"
  test "idle tenants add no queries, and a lapsed run is handled under its own tenant" do
    run = lapsed_run()

    one_tenant = queries_of_a_pass()
    assert [job] = lapsed_stage_jobs()
    assert job.args["tenant"] == run.tenant_id
    TestRepo.delete!(job)

    for _ <- 1..@idle_tenants, do: idle_tenant()

    many_tenants = queries_of_a_pass()

    assert many_tenants == one_tenant,
           "one tenant: #{one_tenant} queries; #{@idle_tenants + 1} tenants: #{many_tenants}"

    assert [job] = lapsed_stage_jobs()
    assert job.args["tenant"] == run.tenant_id

    assert %{success: 1} = Triggers.drain!()
    assert Ash.get!(Run, run.id, authorize?: false).stage_resumes == 1
  end

  @tag subject: "engine/FR-546/a-suspended-tenant-holding-work-is-not-listed"
  test "a suspended tenant's lapsed run gets no job" do
    run = lapsed_run()

    {:ok, _} =
      Lagrange.Tenancy.suspend_tenant(
        Ash.get!(Lagrange.Tenancy.Tenant, run.tenant_id, authorize?: false),
        "unpaid",
        actor: Generators.Accounts.platform_admin()
      )

    :ok = Lagrange.Engine.Run.AshOban.Scheduler.LapsedStage.perform(%Oban.Job{args: %{}})

    assert lapsed_stage_jobs() == []
  end

  defp queries_of_a_pass do
    test = self()
    {:ok, counter} = Agent.start_link(fn -> 0 end)
    id = "sweep-cost-#{inspect(test)}"

    :telemetry.attach(
      id,
      [:lagrange, :platform, :test_repo, :query],
      fn _event, _measure, _meta, _config ->
        if self() == test or test in Process.get(:"$callers", []),
          do: Agent.update(counter, &(&1 + 1))
      end,
      nil
    )

    try do
      for scheduler <- @schedulers, do: :ok = scheduler.perform(%Oban.Job{args: %{}})
      :ok = RunReconcileWorker.perform(%Oban.Job{})
      Agent.get(counter, & &1)
    after
      :telemetry.detach(id)
    end
  end

  defp lapsed_stage_jobs do
    TestRepo.all(from(j in Oban.Job, where: j.worker == @lapsed_stage))
  end

  defp lapsed_run do
    run = live_run()

    Engine.begin_stage!(
      %{run_id: run.id, role: :shout, attempt: 1, input: %{"objective" => "plan"}},
      authorize?: false
    )

    :ok = StageLease.take(run.id, "node-a/1")

    run
    |> Ecto.Changeset.change(
      stage_lease_expires_at: DateTime.add(DateTime.utc_now(), -1, :second)
    )
    |> TestRepo.update!()
  end

  # A healthy run, so each idle tenant is one a pass could ask about.
  defp idle_tenant, do: live_run()

  defp live_run do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.project(owner_ref: tenant.id, name: "sweep-#{tenant.id}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "sweep"}, scope: scope)

    %{
      tenant_id: tenant.id,
      thread_id: thread.id,
      project_id: project.id,
      starting_stage: :shout,
      instruction: "a settings screen",
      scope_snapshot: %{"tenant_id" => tenant.id}
    }
    |> Engine.admit_run!(scope: scope)
    |> Engine.start_run!(%{current_stage: :shout}, scope: scope)
  end
end
