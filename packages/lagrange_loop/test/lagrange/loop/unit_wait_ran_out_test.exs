defmodule Lagrange.Loop.UnitWaitRanOutTest do
  # protects: coding-loop/FR-670 a loop its unit runs whose wait ran out
  # ends the unit with 75 for the unit to start it again, and is not
  # recorded as a crash; any other exit is still a crash.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Loop
  alias Lagrange.Loop.Watch

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}

  # Starts the change through a tick and runs its loop with `runner`, as
  # the loop's unit does.
  defp started!(root) do
    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    opts[:loop]
  end

  defp run!(root, loop, runner),
    do: Watch.run_started(root, loop.id, runner: runner, identity: "A")

  @tag scenario: "coding-loop/FR-670/S1"
  test "a wait that ran out ends the unit with 75 and is no crash", %{dir: dir} do
    root = repo!(dir, @one)
    loop = started!(root)

    assert catch_exit(run!(root, loop, fn _, _, _, _ -> exit({:shutdown, 75}) end)) ==
             {:shutdown, 75}

    assert events(loop, "crashed") == []
    assert Ash.get!(Loop, loop.id).outcome == nil
  end

  @tag scenario: "coding-loop/FR-670/S2"
  test "any other exit of the run is still a crash", %{dir: dir} do
    root = repo!(dir, @one)
    loop = started!(root)

    run!(root, loop, fn _, _, _, _ -> exit({:shutdown, 1}) end)

    assert [crashed] = events(loop, "crashed")
    assert crashed.data["class"] == "change"
    assert Ash.get!(Loop, loop.id).outcome == :failed
  end
end
