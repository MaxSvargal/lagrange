defmodule Axonn.Engine.Port.FakeObligationsTest do
  @moduledoc "The fake agent-runs port can produce every hostile case the port contract names, not only the happy path."
  # Sync: the fake adapter is one named process that every test here resets.
  use ExUnit.Case, async: false
  # guards: the fake agent-runs port can emit every hostile case the port contract names

  alias Axonn.Engine.Port.AgentRuns
  alias Axonn.Engine.Port.Fake
  alias Axonn.Engine.Port.RunView

  import Axonn.Engine.Test.PortMailbox

  setup do
    Axonn.TestKit.Config.with_config(:axonn_engine, [{AgentRuns, adapter: Fake}])

    case Fake.start_link([]) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> Fake.reset()
    end

    thread_id = Ash.UUID.generate()
    {:ok, run} = AgentRuns.start_run(thread_id, "hostile", scope: :fake)
    {:ok, thread_id: thread_id, run: run}
  end

  @tag subject: "Axonn.Engine.Port.Fake/start-reads-enabled-flag"
  test "it refuses to start in a build that did not enable it" do
    # The refusal itself cannot be exercised here -- this build enabled it, and
    # a test that flipped the flag would be testing a runtime branch that
    # production does not have (`start_link/1` is chosen at compile time).
    # What is asserted is that the flag is the thing being read, so
    # `Axonn.Engine.Port.BindingTest` can assert prod does not set it.
    assert Fake.enabled?()
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/events-arriving-out-order"
  test "events arriving out of order", ctx do
    {:ok, subscription, []} = AgentRuns.subscribe(ctx.run.id, scope: :fake)

    {:ok, _} = Fake.emit(ctx.run.id, :stage_started, %{}, deliver: false)
    {:ok, _} = Fake.emit(ctx.run.id, :plan, %{}, [])
    :ok = Fake.replay(ctx.run.id, 1)

    {_subscription, events} = drain(subscription)
    assert Enum.map(events, & &1.seq) == [1, 2]
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/duplicate-replay-live-join"
  test "a duplicate at the replay/live join", ctx do
    {:ok, subscription, []} = AgentRuns.subscribe(ctx.run.id, scope: :fake)
    {:ok, _} = Fake.emit(ctx.run.id, :plan, %{}, [])
    :ok = Fake.replay(ctx.run.id, 1)

    {_subscription, events} = drain(subscription)
    assert Enum.map(events, & &1.seq) == [1], "the duplicate was delivered twice"
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/subscriber-joining-late-including-between"
  test "a subscriber joining late, including between the last event and the terminal one", ctx do
    {:ok, _} = Fake.emit(ctx.run.id, :stage_started, %{}, [])
    {:ok, _} = Fake.emit(ctx.run.id, :stage_finished, %{}, [])

    # The gap the contract singles out: after everything a run will emit, and
    # before it says it is over.
    {:ok, subscription, history} = AgentRuns.subscribe(ctx.run.id, scope: :fake)
    assert Enum.map(history, & &1.kind) == [:stage_started, :stage_finished]

    {:ok, _view} = Fake.terminate(ctx.run.id, :failed, :execution_failed)
    {_subscription, live} = drain(subscription)
    assert [%{kind: :terminal}] = live
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/run-stalls-indefinitely-no-terminal"
  test "a run that stalls indefinitely with no terminal event", ctx do
    {:ok, subscription, []} = AgentRuns.subscribe(ctx.run.id, scope: :fake)
    {:ok, _} = Fake.emit(ctx.run.id, :plan, %{}, [])

    {_subscription, events} = drain(subscription)
    assert [%{kind: :plan}] = events

    {:ok, [%{run: run}]} = AgentRuns.thread_history(ctx.thread_id, scope: :fake)
    refute RunView.terminal?(run), "the fake terminated a run nothing asked it to terminate"
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/terminal-failure-inside-self-heal"
  test "a terminal failure inside a self-heal loop rather than at a stage boundary", ctx do
    {:ok, _} = Fake.emit(ctx.run.id, :stage_started, %{}, [])
    {:ok, _} = Fake.emit(ctx.run.id, :verification_attempt, %{"attempt" => 1}, [])
    {:ok, _} = Fake.emit(ctx.run.id, :verification_attempt, %{"attempt" => 2}, [])
    {:ok, _view} = Fake.terminate(ctx.run.id, :failed, :verification_exhausted)

    {:ok, [%{events: events}]} = AgentRuns.thread_history(ctx.thread_id, scope: :fake)
    kinds = Enum.map(events, & &1.kind)

    assert List.last(kinds) == :terminal
    refute :stage_finished in kinds, "the loop was closed off before it failed"
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/gate-expires-while-decision-flight"
  test "a gate that expires while a decision is in flight", ctx do
    {:ok, _} = Fake.open_gate(ctx.run.id, %{"choose" => ["a", "b"]})
    :ok = Fake.expire_gate(ctx.run.id)

    assert {:error, {:gate_not_open, _id, :expired}} =
             AgentRuns.supply_decision(ctx.run.id, %{"choice" => "a"}, scope: :fake)
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/cancellation-arriving-after-run-has"
  test "a cancellation arriving after the run has already terminated", ctx do
    {:ok, _view} = Fake.terminate(ctx.run.id, :completed, :ok)

    assert {:error, {:run_not_cancellable, _id, :completed}} =
             AgentRuns.cancel_run(ctx.run.id, scope: :fake)
  end

  @tag subject: "Axonn.Engine.Port.AgentRuns/disconnect-reconnect-during-replay"
  test "a disconnect and reconnect during replay", ctx do
    for n <- 1..4, do: {:ok, _} = Fake.emit(ctx.run.id, :plan, %{"n" => n}, deliver: false)

    {:ok, subscription, history} = AgentRuns.subscribe(ctx.run.id, scope: :fake)
    assert length(history) == 4

    # Disconnected part-way through consuming the replay: the consumer had only
    # got as far as event 2 when the socket went.
    :ok = AgentRuns.unsubscribe(subscription)
    partial = 2

    {:ok, _subscription, resumed} =
      AgentRuns.subscribe(ctx.run.id, scope: :fake, after_seq: partial)

    assert Enum.map(resumed, & &1.seq) == [3, 4],
           "the reconnect must resume from what the consumer saw, not from what was sent"
  end
end
