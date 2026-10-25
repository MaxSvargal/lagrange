defmodule Axonn.Engine.CancellationTest do
  @moduledoc "Stopping runs: a named cause, no work left queued, and one ending however often it is asked for (007 T043-T050)."
  # Sync: node_global -- the reconcile sweep and the abandoned trigger run over every tenant's runs.
  use Axonn.Engine.Test.DataCase, async: false
  # guards: unstated -- an inactive tenant has its running runs stopped
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Axonn.TestKit.Context, only: [scope_for: 1]

  alias Axonn.Engine
  alias Axonn.Engine.Run
  alias Axonn.Engine.Cancellation
  alias Axonn.Engine.Gates
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Workers.RunReconcileWorker
  alias Axonn.Engine.Workers.StageWorker

  setup do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "cancel-test")

    {:ok, tenant: tenant, scope: scope, project: project}
  end

  describe "cancelling a run stops it without completing further work (FR-060)" do
    @tag subject: "Axonn.Engine/run-ends-cancelled-named-cause"
    test "the run ends cancelled, by a named cause, with one terminal event", ctx do
      %{run: run} = live_run(ctx)

      assert {:ok, cancelled} = Cancellation.cancel(run, :cancelled_by_user, scope: ctx.scope)
      assert cancelled.state == :cancelled
      assert cancelled.terminal_cause == :cancelled_by_user
      assert cancelled.terminated_at

      assert [_one] = events_of(ctx, run, :terminal)
    end

    @tag subject: "Axonn.Engine/queued-work-cancelled-not-left"
    test "its queued work is cancelled, not left to wake up later", ctx do
      %{run: run} = live_run(ctx)

      {:ok, _job} = StageWorker.enqueue(run, :shout, %{})
      assert [_queued] = jobs_for(run)

      {:ok, _cancelled} = Cancellation.cancel(run, :cancelled_by_user, scope: ctx.scope)

      assert jobs_for(run) == [], "a cancelled run left queued work behind (FR-060)"
    end

    @tag subject: "Axonn.Engine/open-gate-cancelled-run-not"
    test "an open gate is cancelled with the run, not left for the expiry sweep", ctx do
      %{run: run, stage: stage} = live_run(ctx)
      {:ok, gate} = Gates.open(stage, :echo_ack, scope: ctx.scope)

      assert reload(ctx, run).state == :awaiting_input

      {:ok, _cancelled} = Cancellation.cancel(run, :cancelled_by_user, scope: ctx.scope)

      assert Engine.get_gate!(gate.id, scope: ctx.scope).state == :cancelled
    end

    @tag subject: "Axonn.Engine/job-wakes-after-run-ended"
    test "a job that wakes after the run ended adds no event to its history", ctx do
      %{run: run} = live_run(ctx)
      {:ok, _cancelled} = Cancellation.cancel(run, :cancelled_by_user, scope: ctx.scope)

      before = events_of(ctx, run)

      assert {:cancel, {:run_not_executable, _id, :cancelled}} =
               StageWorker.perform(%Oban.Job{
                 args: %{"run_id" => run.id, "role" => "shout", "attempt" => 1, "input" => %{}}
               })

      assert length(events_of(ctx, run)) == length(before),
             "a late result appended to a terminated run's history (FR-063)"
    end
  end

  describe "re-cancelling is a no-op (FR-064)" do
    @tag subject: "Axonn.Engine/second-call-succeeds-does-not"
    test "the second call succeeds, and does not tear down again", ctx do
      %{run: run} = live_run(ctx)

      {:ok, first} = Cancellation.cancel(run, :cancelled_by_user, scope: ctx.scope)

      assert {:ok, second} = Cancellation.cancel(first, :cancelled_by_user, scope: ctx.scope)
      assert second.state == :cancelled
      assert second.terminated_at == first.terminated_at
      assert [_one] = events_of(ctx, run, :terminal)
    end

    @tag subject: "Axonn.Engine/run-ended-some-other-way"
    test "a run that ended some other way is refused distinguishably", ctx do
      %{run: run} = live_run(ctx)
      {:ok, completed} = Engine.complete_run(run, %{}, scope: ctx.scope)

      assert {:error, {:run_not_cancellable, id, :completed}} =
               Cancellation.cancel(completed, :cancelled_by_user, scope: ctx.scope)

      assert id == run.id
    end

    @tag subject: "Axonn.Engine/two-concurrent-cancellations-produce-one"
    test "two concurrent cancellations produce one cancellation, not two", ctx do
      %{run: run} = live_run(ctx)

      results =
        [1, 2]
        |> Enum.map(fn _ ->
          Task.async(fn -> Cancellation.cancel(run, :cancelled_by_user, authorize?: false) end)
        end)
        |> Task.await_many(10_000)

      assert Enum.all?(results, &match?({:ok, %Run{state: :cancelled}}, &1)),
             "a concurrent re-cancel was reported as an error (FR-064): #{inspect(results)}"

      assert [_one] = events_of(ctx, run, :terminal)
    end
  end

  describe "a tenant leaving active stops its runs (FR-065)" do
    @tag subject: "Axonn.Engine/sweep-cancels-them-cause-says"
    test "the sweep cancels them, with the cause that says why", ctx do
      %{run: run} = live_run(ctx)

      {:ok, _tenant} =
        Axonn.Tenancy.suspend_tenant(ctx.tenant, "unpaid",
          actor: Generators.Accounts.platform_admin()
        )

      assert :ok = RunReconcileWorker.perform(%Oban.Job{args: %{}})

      cancelled = Ash.get!(Run, run.id, authorize?: false)
      assert cancelled.state == :cancelled
      assert cancelled.terminal_cause == :cancelled_tenant_inactive
    end

    @tag subject: "Axonn.Engine/run-admitted-but-never-started"
    test "a run admitted but never started is stopped too", ctx do
      # ⚠️ `:admitted` is in neither `executing_states/0` nor
      # `thread_slot_states/0`. A sweep reusing either list would leave exactly
      # the runs that never got a chance to execute free to execute later.
      run = admitted_run(ctx)
      assert run.state == :admitted

      {:ok, _tenant} =
        Axonn.Tenancy.suspend_tenant(ctx.tenant, "unpaid",
          actor: Generators.Accounts.platform_admin()
        )

      assert :ok = RunReconcileWorker.perform(%Oban.Job{args: %{}})

      assert Ash.get!(Run, run.id, authorize?: false).state == :cancelled
    end
  end

  describe "deleting a thread cancels its runs (FR-066)" do
    @tag subject: "Axonn.Engine/delete-itself-cancels-them"
    test "the delete itself cancels them", ctx do
      %{run: run, thread: thread} = live_run(ctx)

      {:ok, _thread} = Engine.delete_thread(thread, %{}, scope: ctx.scope)

      cancelled = Ash.get!(Run, run.id, authorize?: false)
      assert cancelled.state == :cancelled
      assert cancelled.terminal_cause == :cancelled_thread_deleted
    end

    @tag subject: "Axonn.Engine/sweep-catches-what-lost-node"
    test "and the sweep catches what a lost node would have missed", ctx do
      %{run: run, thread: thread} = live_run(ctx)

      # Marked deleted without the hook: the state a node dying between the
      # commit and the hook leaves behind.
      thread
      |> Ecto.Changeset.change(state: :deleted, deleted_at: DateTime.utc_now())
      |> Axonn.Platform.TestRepo.update!()

      assert Ash.get!(Run, run.id, authorize?: false).state == :running

      assert %{failure: 0} =
               AshOban.Test.schedule_and_run_triggers({Run, :abandoned})

      cancelled = Ash.get!(Run, run.id, authorize?: false)
      assert cancelled.state == :cancelled
      assert cancelled.terminal_cause == :cancelled_thread_deleted
    end
  end

  describe "the gate-expiry sweep is configured to actually run" do
    @tag subject: "Axonn.Engine.Gate/gate-expiry-sweep-scheduled-trigger"
    test "and the gate-expiry sweep is scheduled as a trigger, not a cron worker" do
      trigger = AshOban.Info.oban_trigger(Axonn.Engine.Gate, :expire)

      assert trigger.scheduler_cron not in [false, nil],
             "an unscheduled trigger is a sweep nobody runs"
    end
  end

  defp admitted_run(ctx, attrs \\ []) do
    thread = new_thread(ctx)

    Engine.admit_run!(
      Enum.into(attrs, %{
        tenant_id: ctx.tenant.id,
        thread_id: thread.id,
        project_id: ctx.project.id,
        starting_stage: :shout,
        instruction: "do the thing",
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      }),
      scope: ctx.scope
    )
  end

  defp live_run(ctx, attrs \\ []) do
    run = admitted_run(ctx, attrs)
    run = Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, attempt: 1, input: %{}},
        scope: ctx.scope
      )

    %{run: run, thread: Engine.get_thread!(run.thread_id, scope: ctx.scope), stage: stage}
  end

  # One thread per run: `FR-070` allows one live run per thread.
  defp new_thread(ctx) do
    Engine.open_thread!(
      ctx.tenant.id,
      ctx.project.id,
      %{title: "cancel-#{System.unique_integer([:positive])}"},
      scope: ctx.scope
    )
  end

  defp reload(_ctx, %Run{id: id}), do: Ash.get!(Run, id, authorize?: false)

  defp events_of(_ctx, %Run{id: id}),
    do: Engine.list_events_for_run!(id, authorize?: false)

  defp events_of(ctx, run, kind), do: ctx |> events_of(run) |> Enum.filter(&(&1.kind == kind))

  defp jobs_for(%Run{id: id}), do: Enum.filter(all_enqueued(), &(&1.args["run_id"] == id))
end
