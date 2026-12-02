defmodule Lagrange.Engine.SweepCostTest do
  # Sync: node_global -- a pass reads every tenant's rows, so another test's commit skews the count
  use Lagrange.Engine.Test.DataCase,
    async: false,
    reason: "a pass reads every tenant's rows, so another test's commit skews the count"

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.StageLease
  alias Lagrange.Engine.Tenants.WithWork
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Test.Triggers
  alias Lagrange.Engine.Workers.RunReconcileWorker
  alias Lagrange.Platform.TestRepo

  @idle_tenants 50
  @lapsed_stage "Lagrange.Engine.Run.AshOban.Worker.LapsedStage"
  @stranded "Lagrange.Engine.Run.AshOban.Worker.Stranded"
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

  @tag scenario: "engine/FR-548/S1"
  test "a backlog adds one fetched row per tenant, not one per run" do
    before = %{
      lapsed_stages: rows_fetched_listing(:lapsed_stages),
      stranded: rows_fetched_listing(:stranded)
    }

    tenants = for _ <- 1..2, do: Generators.Tenancy.active_tenant()

    for tenant <- tenants, _ <- 1..4 do
      lapsed_run(tenant)
      stale_run(tenant)
    end

    for {read, fetched} <- before do
      assert rows_fetched_listing(read) == fetched + length(tenants), "#{read} fetched per run"

      listed = WithWork.list_tenants(resource: Run, read: read)
      assert Enum.all?(tenants, &(&1.id in listed)), "#{read} lost a tenant"
    end
  end

  @tag scenario: "engine/FR-548/S2"
  test "a run holding a sandbox hides no other run of its tenant" do
    tenant = Generators.Tenancy.active_tenant()
    held = stale_run(tenant, sandbox?: true, minutes: 240)
    free = stale_run(tenant, minutes: 120)

    only_held = stale_run(Generators.Tenancy.active_tenant(), sandbox?: true, minutes: 240)

    listed = WithWork.list_tenants(resource: Run, read: :stranded)
    assert tenant.id in listed
    assert only_held.tenant_id in listed, "a listing may hold a tenant its pass finds empty"

    :ok = Lagrange.Engine.Run.AshOban.Scheduler.Stranded.perform(%Oban.Job{args: %{}})

    jobs = TestRepo.all(from(j in Oban.Job, where: j.worker == @stranded))
    ids = Enum.map(jobs, & &1.args["primary_key"]["id"])

    assert free.id in ids
    refute held.id in ids
    refute only_held.id in ids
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

  defp rows_fetched_listing(read) do
    test = self()
    {:ok, counter} = Agent.start_link(fn -> 0 end)
    id = "sweep-rows-#{inspect(test)}"

    :telemetry.attach(
      id,
      [:lagrange, :platform, :test_repo, :query],
      fn _event, _measure, meta, _config ->
        case meta do
          %{source: "engine_runs", result: {:ok, %{num_rows: rows}}} when self() == test ->
            Agent.update(counter, &(&1 + rows))

          _other ->
            :ok
        end
      end,
      nil
    )

    try do
      WithWork.list_tenants(resource: Run, read: read)
      Agent.get(counter, & &1)
    after
      :telemetry.detach(id)
    end
  end

  defp lapsed_stage_jobs do
    TestRepo.all(from(j in Oban.Job, where: j.worker == @lapsed_stage))
  end

  defp lapsed_run(tenant \\ Generators.Tenancy.active_tenant()) do
    run = live_run(tenant)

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
  defp idle_tenant, do: live_run(Generators.Tenancy.active_tenant())

  defp stale_run(tenant, opts \\ []) do
    run = live_run(tenant)

    if opts[:sandbox?] do
      Engine.record_run_attachment!(
        run,
        :sandbox,
        %{sandbox_ref: "sandbox-#{run.id}", provisioned?: true},
        scope: scope_for(tenant.id)
      )
    end

    id = Ecto.UUID.dump!(run.id)
    minutes = Keyword.get(opts, :minutes, 120)

    TestRepo.query!(
      "UPDATE engine_runs SET updated_at = updated_at - make_interval(mins => $2) WHERE id = $1",
      [id, minutes]
    )

    TestRepo.query!(
      "UPDATE engine_run_events SET inserted_at = inserted_at - make_interval(mins => $2) " <>
        "WHERE run_id = $1",
      [id, minutes]
    )

    run
  end

  defp live_run(tenant) do
    scope = scope_for(tenant.id)
    name = "sweep-#{System.unique_integer([:positive])}"
    project = Generators.project(owner_ref: tenant.id, name: name)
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
