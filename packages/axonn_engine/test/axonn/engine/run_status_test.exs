defmodule Axonn.Engine.RunStatusTest do
  @moduledoc """
  `Axonn.Engine.RunStatus.derive/1`'s exhaustive mapping
  (`contracts/run-status-derivation.md`).

  Two halves. The mapping table itself is asserted against hand-built
  `RunView.t()` structs -- the independent oracle is `Run`'s own
  `AshStateMachine` transition list (`agent_run.ex`, read directly rather than
  paraphrased): `:admitted`, `:running`, `:awaiting_input`, `:completed`,
  `:failed`, `:cancelled`, `:expired`. A hand-built struct, not
  `Axonn.Engine.Port.Fake`'s API, is the oracle for this half -- the mapping
  table is what is under test, not the fake's behaviour.

  The second half proves the *port-facing* side: that `thread_history/2` on
  the fake returns a `run.state` this mapping already handles correctly under
  every adversarial primitive the port contract requires the fake support
  -- out-of-order arrival, a terminal failure with no prior
  `stage_finished`, a run parked at a gate.
  """
  # Sync: named_process -- Axonn.Engine.Port.Fake is one named store every user resets.
  use ExUnit.Case, async: false
  # guards: unstated -- every run state maps to one studio status, and an unknown one to unknown
  use ExUnitProperties

  alias Axonn.Engine.Port.AgentRuns
  alias Axonn.Engine.Port.Fake
  alias Axonn.Engine.Port.RunView
  alias Axonn.Engine.RunStatus

  describe "the mapping table, against hand-built RunView structs" do
    # ⚠️ `:queued`, not `:in_progress`: a run that never started must not look
    # like one that hung mid-stage (`agents`: "an admitted run and a running
    # run are distinguishable").
    @tag subject: "Axonn.Engine.RunStatus.derive/1/admitted-queued"
    test "admitted -> queued" do
      assert RunStatus.derive(ok_history(:admitted)) == :queued
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/running-progress"
    test "running -> in_progress" do
      assert RunStatus.derive(ok_history(:running)) == :in_progress
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/awaiting-input-awaiting-decision"
    test "awaiting_input -> awaiting_decision" do
      assert RunStatus.derive(ok_history(:awaiting_input)) == :awaiting_decision
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/completed-completed"
    test "completed -> completed" do
      assert RunStatus.derive(ok_history(:completed)) == :completed
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/failed-failed"
    test "failed -> failed" do
      assert RunStatus.derive(ok_history(:failed)) == :failed
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/cancelled-cancelled"
    test "cancelled -> cancelled" do
      assert RunStatus.derive(ok_history(:cancelled)) == :cancelled
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/expired-failed-decision-not-gap"
    test "expired -> failed (decision, not a gap -- data-model.md)" do
      assert RunStatus.derive(ok_history(:expired)) == :failed
    end

    # ⚠️ A property over the run-state type, not a test per pair: a table free
    # to answer any two states alike lets a later state join them unnoticed.
    #
    # `AshStateMachine.Info.state_machine_all_states/1` is the independent
    # oracle the moduledoc names, read from the resource rather than restated.
    @tag subject: "Axonn.Engine.RunStatus.derive/1/two-run-states-answer-alike"
    property "two run states answer alike only where the mapping says they may" do
      declared = RunStatus.equivalent_states()

      check all(
              left <- StreamData.member_of(run_states()),
              right <- StreamData.member_of(run_states()),
              left != right,
              max_runs: 60
            ) do
        equivalent? = Enum.any?(declared, &(left in &1 and right in &1))

        same_answer? = RunStatus.derive(ok_history(left)) == RunStatus.derive(ok_history(right))

        assert same_answer? == equivalent?,
               "#{left} and #{right} answered " <>
                 "#{inspect(RunStatus.derive(ok_history(left)))} and " <>
                 "#{inspect(RunStatus.derive(ok_history(right)))}"
      end
    end

    # The property is worth nothing if the declared collapse is empty or the
    # state list is a singleton -- both would make every generated pair
    # trivially distinct.
    @tag subject: "Axonn.Engine.RunStatus.equivalent_states/0"
    test "the oracle has something to say" do
      assert length(run_states()) >= 7
      assert RunStatus.equivalent_states() == [[:expired, :failed]]
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/unrecognised-state-atom-unknown-not"
    test "an unrecognised state atom -> unknown, not a raise" do
      assert RunStatus.derive(ok_history(:some_future_state)) == :unknown
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/port-error-unknown-not-raise"
    test "a port error -> unknown, not a raise or a propagated reason" do
      assert RunStatus.derive({:error, :timeout}) == :unknown
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/only-most-recent-run-list"
    test "only the most recent run (List.last/1) determines status" do
      history = [
        run_history(:completed, "run-older"),
        run_history(:failed, "run-newer")
      ]

      assert RunStatus.derive({:ok, history}) == :failed
    end
  end

  describe "against Port.Fake's adversarial primitives" do
    setup do
      AxonnTestKit.Config.with_config(:axonn_engine, [{AgentRuns, adapter: Fake}])

      start_supervised!(Fake)

      thread_id = Ash.UUID.generate()
      {:ok, run} = AgentRuns.start_run(thread_id, "run status probe", scope: :fake)
      {:ok, thread_id: thread_id, run: run}
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/events-arriving-out-order-still"
    test "events arriving out of order still leave run.state correct", ctx do
      {:ok, _} = Fake.emit(ctx.run.id, :stage_started, %{}, deliver: false)
      {:ok, _} = Fake.emit(ctx.run.id, :plan, %{}, [])
      :ok = Fake.replay(ctx.run.id, 1)

      {:ok, _} = Fake.terminate(ctx.run.id, :completed, :ok)

      assert RunStatus.derive(AgentRuns.thread_history(ctx.thread_id, scope: :fake)) ==
               :completed
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/terminal-failure-inside-self-heal"
    test "a terminal failure inside a self-heal loop, with no prior stage_finished", ctx do
      {:ok, _} = Fake.emit(ctx.run.id, :verification_attempt, %{}, [])
      {:ok, _} = Fake.terminate(ctx.run.id, :failed, :verification_exhausted)

      assert RunStatus.derive(AgentRuns.thread_history(ctx.thread_id, scope: :fake)) == :failed
    end

    @tag subject: "Axonn.Engine.RunStatus.derive/1/run-parked-at-open-gate"
    test "a run parked at an open gate derives as awaiting_decision", ctx do
      {:ok, _} = Fake.open_gate(ctx.run.id, %{})

      assert RunStatus.derive(AgentRuns.thread_history(ctx.thread_id, scope: :fake)) ==
               :awaiting_decision
    end

    # The claim is "not `:unknown`" -- a stalled run must still report a status
    # a surface can render. The fake's run is admitted and never transitions,
    # so the status it reports is the queued one.
    @tag subject: "Axonn.Engine.RunStatus.derive/1/run-stalls-no-terminal-event"
    test "a run that stalls with no terminal event derives as a real status, not unknown", ctx do
      {:ok, _} = Fake.emit(ctx.run.id, :stage_started, %{}, [])

      assert RunStatus.derive(AgentRuns.thread_history(ctx.thread_id, scope: :fake)) ==
               :queued
    end
  end

  defp run_states, do: AshStateMachine.Info.state_machine_all_states(Axonn.Engine.Run)

  defp ok_history(state), do: {:ok, [run_history(state)]}

  defp run_history(state, run_id \\ nil) do
    %{
      run: %RunView{
        id: run_id || Ash.UUID.generate(),
        thread_id: Ash.UUID.generate(),
        instruction: "probe",
        state: state,
        starting_stage: :planner,
        route: :brief
      },
      events: []
    }
  end
end
