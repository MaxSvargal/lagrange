defmodule Lagrange.Engine.Test.DriveTest do
  @moduledoc """
  `engine/FR-447`, `agents/FR-464`: the kit says why it stopped driving a run,
  raises on a run it could not settle, and moves a stage snoozed at the
  stage cap by the engine's clock.
  """
  # Sync: node_global -- fills the echo pipeline's node-wide stage supervisor and counts its children.
  use Lagrange.Engine.Test.Case, async: false

  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.StageRunner
  alias Lagrange.Engine.Test.EchoPipeline
  alias Lagrange.Engine.Test.Flows

  setup do
    supervisor = StageRunner.supervisor(:echo)
    on_exit(fn -> release(supervisor) end)
    %{supervisor: supervisor}
  end

  @tag subject: "Lagrange.Engine.Test/run-parks-ends-waits-signal"
  test "a run that parks, ends or waits on a signal says so", %{scope: scope} do
    parked = run(EchoPipeline, "say it", scope: scope)
    assert parked.stop == :gate
    assert answer(parked, :approve).stop == :ended
    assert run(Flows.Signals, %{}, scope: scope).stop == :signal
  end

  @tag subject: "Lagrange.Engine.Test/stage-snoozed-stage-cap-runs"
  test "a stage snoozed at the stage cap runs when the clock reaches its snooze",
       %{scope: scope, supervisor: supervisor} do
    :ok = Clock.Fake.bind()
    fill(supervisor)

    snoozed = run(EchoPipeline, "say it", scope: scope)
    assert snoozed.stop == :timer
    assert snoozed.gate == nil

    release(supervisor)
    assert tick(snoozed, 4_999).stop == :timer

    parked = tick(snoozed, 1)
    assert parked.stop == :gate
    assert parked.gate.kind == :echo_ack
  end

  @tag subject: "Lagrange.Engine.Test/run-left-snoozed-past-deadline"
  test "a run left snoozed past the deadline raises, naming its state and jobs",
       %{scope: scope, supervisor: supervisor} do
    fill(supervisor)
    :ok = within(300)

    error = assert_raise RuntimeError, fn -> run(EchoPipeline, "say it", scope: scope) end
    assert error.message =~ "the 300 ms deadline"
    assert error.message =~ "the run running at :shout"
    assert error.message =~ "stages/shout scheduled"
  end

  @tag subject: "engine/FR-447/stage-processes"
  test "a stage running is a stage process, and a parked run leaves none",
       %{scope: scope, supervisor: supervisor} do
    fill(supervisor)
    blockers = Enum.filter(Task.Supervisor.children(supervisor), &blocker?/1)
    assert blockers != []
    assert Enum.all?(blockers, &(&1 in stage_processes()))

    release(supervisor)
    assert run(EchoPipeline, "say it", scope: scope).stop == :gate
    assert stage_processes() == []
  end

  defp fill(supervisor) do
    parent = self()
    spawn(fn -> send(parent, {:filled, start_until_full(supervisor)}) end)

    receive do
      {:filled, count} when count > 0 -> :ok
    after
      5_000 -> flunk("the echo stage supervisor did not fill")
    end
  end

  defp start_until_full(supervisor, started \\ 0) do
    case Task.Supervisor.start_child(supervisor, &block/0) do
      {:ok, _pid} -> start_until_full(supervisor, started + 1)
      {:error, :max_children} -> started
    end
  end

  defp release(supervisor) do
    for pid <- Task.Supervisor.children(supervisor), blocker?(pid) do
      Task.Supervisor.terminate_child(supervisor, pid)
    end
  end

  defp block do
    Process.put(__MODULE__, :blocker)
    receive(do: (:stop -> :ok))
  end

  defp blocker?(pid) do
    case Process.info(pid, :dictionary) do
      {:dictionary, dictionary} -> dictionary[__MODULE__] == :blocker
      nil -> false
    end
  end
end
