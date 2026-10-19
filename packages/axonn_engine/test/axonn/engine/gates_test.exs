defmodule Axonn.Engine.GatesTest do
  @moduledoc """
  Decision gates, end to end: a gate parks a run, survives a platform restart
  (`FR-051`), and a sweep racing a decision fails with a specific cause (`FR-081`).
  """
  # Sync: restarts the engine runtime and counts the stage supervisor's children.
  use Axonn.Engine.Test.DataCase, async: false
  use Oban.Testing, repo: Axonn.Platform.TestRepo
  import Axonn.Engine.Test.SharedHelpers, only: [backdate!: 1]

  alias Axonn.Engine
  alias Axonn.Engine.Run
  alias Axonn.Engine.Gates
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Workers.StageWorker

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "gates-test")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "gates"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "say the thing",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: scope)

    stage =
      Engine.begin_stage!(
        %{
          run_id: run.id,
          role: :shout,
          attempt: 1,
          input: %{"objective" => "say"}
        },
        scope: scope
      )

    {:ok, tenant: tenant, scope: scope, project: project, thread: thread, run: run, stage: stage}
  end

  describe "opening a gate suspends the run (FR-050, FR-052)" do
    @tag subject: "Axonn.Engine/run-parks-gate-parking-one"
    test "the run parks, and the gate and the parking are one write", ctx do
      {:ok, gate} =
        Gates.open(ctx.stage, :echo_ack, awaited: %{"replies" => 3}, scope: ctx.scope)

      assert gate.state == :open
      assert reload(ctx).state == :awaiting_input
    end

    # guards: agents-roles requirement: a gate names the decision it is waiting on
    @tag subject: "Axonn.Engine/gate-opened-event-carries-what"
    test "the gate_opened event carries what is awaited", ctx do
      {:ok, gate} =
        Gates.open(ctx.stage, :echo_ack, awaited: %{"replies" => 3}, scope: ctx.scope)

      assert [event] = events_of(ctx, :gate_opened)
      assert event.payload["gate_id"] == gate.id
      assert event.payload["awaited"] == %{"replies" => 3}
      assert event.stage_id == ctx.stage.id
    end

    @tag subject: "Axonn.Engine.Gates/run-cannot-hold-two-open"
    test "a run cannot hold two open gates", ctx do
      {:ok, _gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)

      # ⚠️ Asserts the partial unique index's message, not `{:error, _}`: an
      # already-parked run would also fail here.
      assert {:error, error} = Gates.open(ctx.stage, :plan_approval, scope: ctx.scope)
      assert Exception.message(error) =~ "already has an open decision gate"
    end
  end

  describe "a run parked at a gate holds nothing, across a restart (FR-051, FR-052)" do
    @tag subject: "Axonn.Engine/no-job-no-agent-does"
    test "no job, no agent, and it does not count against the tenant's cap", ctx do
      # A job for the run, queued before it parks, so "zero jobs" is a claim
      # about release rather than about a queue that was always empty.
      {:ok, _job} = StageWorker.enqueue(ctx.run, :shout, %{})
      assert [_queued] = stage_jobs_for(ctx.run)

      {:ok, _gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)

      restart_platform!()

      # ⚠️ Asserted after the restart: a sleeping live process would pass the
      # same checks before it.
      run = reload(ctx)
      assert run.state == :awaiting_input, "the run resumed or failed across a restart (FR-051)"

      assert stage_jobs_for(ctx.run) == [], "a parked run still held a stage job (FR-052)"

      assert Axonn.Engine.StageRunner.processes() == [],
             "a parked run still held an AgentServer (FR-052, research R8)"

      # ⚠️ Stands in for `active_runs`: `awaiting_input` is outside
      # `Run.executing_states/0`, the query the cap counts.
      {:ok, active} = Engine.list_active_runs(scope: ctx.scope)
      refute ctx.run.id in Enum.map(active, & &1.id)

      # And the thread's slot is still held, which is the *other* list.
      {:ok, occupying} = Engine.list_runs_occupying_threads(scope: ctx.scope)
      assert ctx.run.id in Enum.map(occupying, & &1.id)
    end

    @tag subject: "Axonn.Engine/decision-resumes-stage-after-gate"
    test "the decision resumes it at the stage after the gate, outputs intact (FR-053)", ctx do
      Engine.finish_stage!(ctx.stage, :ok, %{output: %{"replies" => ["a", "b"]}},
        scope: ctx.scope
      )

      stage = Engine.get_stage!(ctx.stage.id, scope: ctx.scope)

      {:ok, gate} = Gates.open(stage, :echo_ack, scope: ctx.scope)
      restart_platform!()

      {:ok, run} =
        Gates.decide(gate.id, :approve, %{"choice" => "a"}, scope: ctx.scope, answered: true)

      assert run.state == :running
      assert run.current_stage == :say, "resumed at the gate's stage rather than after it"

      # Prior stages' outputs are intact: they are rows, not process state.
      assert Axonn.Engine.stage_product(Engine.get_stage!(stage.id, scope: ctx.scope), :output) ==
               %{"replies" => ["a", "b"]}

      assert [job] = stage_jobs_for(ctx.run)
      assert job.args["role"] == "say"
      assert job.args["input"]["gate_decision"] == %{"action" => "approve", "choice" => "a"}
    end
  end

  describe "rejection records which of two things it did (FR-054)" do
    @tag subject: "Axonn.Engine/retry-returns-run-producing-role"
    test ":retry returns the run to the producing role as a new attempt", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)
      {:ok, run} = Gates.reject(gate.id, :retry, scope: ctx.scope)

      assert run.state == :running
      assert run.current_stage == :shout

      assert Engine.get_gate!(gate.id, scope: ctx.scope).rejection_disposition == :retry

      assert [job] = stage_jobs_for(ctx.run)
      assert job.args["role"] == "shout"
      assert job.args["pass"] == nil
      assert job.args["attempt"] == 2, "a retry must be a new attempt, not the same stage again"
    end

    @tag subject: "Axonn.Engine/terminate-ends-run-cause-not"
    test ":terminate ends the run with a cause that is not a cancellation", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)
      {:ok, run} = Gates.reject(gate.id, :terminate, scope: ctx.scope)

      assert run.state == :failed

      # ⚠️ `FR-081`: a person stopping the run is its own cause, not a timeout,
      # an execution failure or a cancellation.
      assert run.terminal_cause == :rejected_at_gate
      assert Engine.get_gate!(gate.id, scope: ctx.scope).rejection_disposition == :terminate

      assert stage_jobs_for(ctx.run) == []
    end
  end

  describe "an engine gate's declared actions (agents/FR-454)" do
    @tag subject: "Axonn.Engine/plan-approval-s-revise-runs"
    test "plan_approval's revise runs the stage that opened it again, as a new attempt", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :plan_approval, scope: ctx.scope)
      {:ok, run} = Gates.decide(gate.id, :revise, %{}, scope: ctx.scope)

      assert run.state == :running
      assert [job] = stage_jobs_for(ctx.run)
      assert job.args["role"] == "shout"
      assert job.args["pass"] == nil
      assert job.args["attempt"] == 2, "revise resumed the run instead of planning again"
      assert Engine.get_gate!(gate.id, scope: ctx.scope).decision == %{"action" => "revise"}
    end

    @tag subject: "Axonn.Engine.Gates/verification-override-s-stop-cancels"
    test "verification_override's stop cancels the run", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :verification_override, scope: ctx.scope)
      {:ok, run} = Gates.decide(gate.id, :stop, %{}, scope: ctx.scope)

      assert run.state == :cancelled
      assert stage_jobs_for(ctx.run) == []
    end

    @tag subject: "Axonn.Engine/paused-s-resume-continues-stopped"
    test "paused's resume continues the stopped stage, as the corner's resume does", ctx do
      {:ok, gate} = Axonn.Engine.Pause.request(ctx.run, scope: ctx.scope)
      {:ok, run} = Gates.decide(gate.id, :resume, %{}, scope: ctx.scope)

      assert run.state == :running
      assert [job] = stage_jobs_for(ctx.run)
      assert job.args["role"] == "shout"
      assert job.args["attempt"] == 1
      assert [event] = events_of(ctx, :gate_decided)
      assert event.payload["paused"] == true, "resume moved the run on instead of continuing it"
    end

    @tag subject: "Axonn.Engine.Gates/paused-s-stop-ends-run"
    test "paused's stop ends the run rather than resuming it", ctx do
      {:ok, gate} = Axonn.Engine.Pause.request(ctx.run, scope: ctx.scope)
      {:ok, run} = Gates.decide(gate.id, :stop, %{}, scope: ctx.scope)

      assert run.state == :cancelled
      assert stage_jobs_for(ctx.run) == []
    end
  end

  describe "a decision on an expired gate is refused distinguishably (FR-055, FR-056)" do
    @tag subject: "Axonn.Engine/sweep-expires-gate-run"
    test "the sweep expires the gate and its run", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)
      backdate!(gate)

      # The production path: `Gate.:expire`'s trigger.
      assert %{failure: 0} =
               AshOban.Test.schedule_and_run_triggers({Axonn.Engine.Gate, :expire})

      assert Engine.get_gate!(gate.id, scope: ctx.scope).state == :expired

      run = reload(ctx)
      assert run.state == :expired
      assert run.terminal_cause == :gate_expired
    end

    @tag subject: "Axonn.Engine/decision-afterwards-names-state-found"
    test "a decision afterwards names the state it found, and does not revive the run", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)
      backdate!(gate)

      assert %{failure: 0} =
               AshOban.Test.schedule_and_run_triggers({Axonn.Engine.Gate, :expire})

      # ⚠️ The specific error: a generic one would pass "it was refused" and
      # collapse the causes `FR-081` keeps apart.
      assert {:error, {:gate_not_open, gate_id, :expired}} =
               Gates.decide(gate.id, :approve, %{"choice" => "a"}, scope: ctx.scope, answered: true)

      assert gate_id == gate.id
      assert reload(ctx).state == :expired, "a refused decision revived a terminated run"
    end

    @tag subject: "Axonn.Engine/run-concurrently-exactly-one-wins"
    test "🔒 run concurrently, exactly one wins and the loser is named", ctx do
      # ⚠️ Twenty-five times: one attempt at a race is a coin toss. The guard
      # sits in a subquery `READ COMMITTED` does not re-evaluate after a row
      # lock, so both transitions out of `:open` can commit.
      for attempt <- 1..25 do
        {:ok, gate} = fresh_gate(ctx, attempt)
        backdate!(gate)

        sweep =
          Task.async(fn ->
            AshOban.Test.schedule_and_run_triggers({Axonn.Engine.Gate, :expire})
          end)

        decide =
          Task.async(fn ->
            Gates.decide(gate.id, :approve, %{"choice" => "a"}, scope: ctx.scope, answered: true)
          end)

        _swept = Task.await(sweep, 5_000)
        decided = Task.await(decide, 5_000)

        final = Engine.get_gate!(gate.id, scope: ctx.scope)
        run = Engine.get_run!(gate.run_id, scope: ctx.scope)

        case decided do
          {:ok, _resumed} ->
            assert final.state == :decided,
                   "attempt #{attempt}: the decision succeeded and the gate ended #{final.state}"

            assert run.state == :running,
                   "attempt #{attempt}: the decision succeeded and the run ended #{run.state}"

          {:error, {:gate_not_open, _id, named}} ->
            # The state named is the one the winner left behind, not a guess.
            assert named == final.state, "attempt #{attempt}: refusal named #{named}"
            assert final.state == :expired
            assert run.state == :expired
        end
      end
    end
  end

  describe "a decision that cannot resume its run leaves the gate open" do
    # The run ends behind the gate's back, so the resume after the gate's own
    # transition is refused. Committed piecemeal, that leaves a decided gate
    # over a run nothing will ever advance.
    @tag subject: "Axonn.Engine/deciding-rolls-gate-back-when"
    test "deciding rolls the gate back when the run refuses to resume", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)
      {:ok, _failed} = Engine.fail_run(reload(ctx), :execution_failed, %{}, scope: ctx.scope)

      assert {:error, _reason} =
               Gates.decide(gate.id, :approve, %{"choice" => "a"}, scope: ctx.scope, answered: true)

      assert Engine.get_gate!(gate.id, scope: ctx.scope).state == :open
      assert stage_jobs_for(ctx.run) == []
    end

    @tag subject: "Axonn.Engine/retry-rolls-gate-back-when"
    test "a retry rolls the gate back when the run refuses to resume", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)
      {:ok, _failed} = Engine.fail_run(reload(ctx), :execution_failed, %{}, scope: ctx.scope)

      assert {:error, _reason} = Gates.reject(gate.id, :retry, scope: ctx.scope)

      gate = Engine.get_gate!(gate.id, scope: ctx.scope)
      assert gate.state == :open
      assert gate.rejection_disposition == nil
      assert stage_jobs_for(ctx.run) == []
    end
  end

  describe "the last delivery is the newest decided pause" do
    @tag subject: "Axonn.Engine/later-pause-wins-later-gate"
    test "🔒 a later pause wins, and a later gate of another kind is not a delivery", ctx do
      for sentence <- ["the first sentence", "the second sentence"] do
        {:ok, gate} = Gates.open(ctx.stage, :paused, scope: ctx.scope)

        {:ok, _run} =
          Gates.decide(gate.id, :resume, %{"sentence" => sentence},
            scope: ctx.scope,
            answered: true
          )
      end

      {:ok, gate} = Gates.open(ctx.stage, :echo_ack, scope: ctx.scope)

      {:ok, _run} =
        Gates.decide(gate.id, :approve, %{"sentence" => "not a delivery"},
          scope: ctx.scope,
          answered: true
        )

      assert %{sentence: "the second sentence"} =
               Axonn.Engine.Pause.last_delivery!(reload(ctx), scope: ctx.scope)
    end

    @tag subject: "Axonn.Engine/run-never-resumed-pause-has"
    test "a run never resumed from a pause has no delivery to report", ctx do
      {:ok, gate} = Gates.open(ctx.stage, :paused, scope: ctx.scope)
      assert gate.state == :open

      assert_raise ArgumentError, ~r/no sentence delivered/, fn ->
        Axonn.Engine.Pause.last_delivery!(reload(ctx), scope: ctx.scope)
      end
    end
  end

  # --- helpers ----------------------------------------------------------------

  defp reload(ctx), do: Engine.get_run!(ctx.run.id, scope: ctx.scope)

  # A run and a stage of its own per attempt. One run cannot host twenty-five
  # gates: the partial unique index allows one open at a time, and a decided
  # run is not parked again.
  defp fresh_gate(ctx, attempt) do
    thread =
      Engine.open_thread!(
        ctx.tenant.id,
        ctx.project.id,
        %{title: "race-#{attempt}"},
        scope: ctx.scope
      )

    run =
      Engine.admit_run!(
        %{
          tenant_id: ctx.tenant.id,
          thread_id: thread.id,
          project_id: ctx.project.id,
          route: :echo,
          instruction: "race #{attempt}",
          scope_snapshot: %{"tenant_id" => ctx.tenant.id}
        },
        scope: ctx.scope
      )

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, attempt: 1, input: %{}},
        scope: ctx.scope
      )

    Gates.open(stage, :echo_ack, scope: ctx.scope)
  end

  defp events_of(ctx, kind) do
    ctx.run.id
    |> Engine.list_events_for_run!(scope: ctx.scope)
    |> Enum.filter(&(&1.kind == kind))
  end

  # ⚠️ Scoped to the stage queue -- see the same helper in `pipeline_test.exs`.
  # A run that ends at a gate also enqueues a `notifications` job, and these
  # assertions are about the stage the gate did or did not dispatch.
  defp stage_jobs_for(%Run{id: id}) do
    Enum.filter(all_enqueued(), &(&1.args["run_id"] == id and &1.queue == "stages"))
  end

  # As close to `FR-051`'s "platform restart" as a test can get without leaving
  # the VM: every process that could have been holding the run is replaced, and
  # only the database survives -- which is the claim under test.
  defp restart_platform! do
    :ok = Supervisor.terminate_child(Axonn.Engine.Supervisor, Axonn.Engine.Runtime)
    {:ok, _pid} = Supervisor.restart_child(Axonn.Engine.Supervisor, Axonn.Engine.Runtime)
    :ok
  end
end
