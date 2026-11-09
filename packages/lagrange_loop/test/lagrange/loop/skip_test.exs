defmodule Lagrange.Loop.SkipTest do
  # protects: the unattended loop starts no run for a task a person does or one
  # that waits for an unlanded change, says why once, and goes on.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Status, Tasks}

  defp root!(dir, lines, others \\ %{}),
    do: repo!(dir, Map.merge(%{"c" => %{tasks: tasks(lines)}}, others))

  @tag scenario: "coding-loop/FR-235/S1"
  test "coding-loop/FR-235/S1 an attended task is skipped with its reason and the next task runs",
       %{dir: dir} do
    root =
      root!(dir, [
        "1.1 (attended, {person: machine}) Run the live tier",
        "1.2 Build it"
      ])

    {{:ok, outcome, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert outcome == :waiting
    assert Enum.map(runs(loop), & &1.task) == ["1.2"]

    assert [%{change: "c", data: %{"task" => "1.1", "reason" => reason}}] =
             events(loop, "skipped")

    assert reason =~ "attended"
    assert Status.report(root) =~ "c 1.1: attended"
  end

  @tag scenario: "coding-loop/FR-235/S2"
  test "coding-loop/FR-235/S2 a task after an unlanded change is skipped, and runs once that change is archived",
       %{dir: dir} do
    line = "1.1 After `x` lands, wire it in"
    root = root!(dir, [line, "1.2 Build it"], %{"x" => %{tasks: tasks(["1.1 Other"])}})

    assert {[%{id: "1.2"}], [{%{id: "1.1"}, reason}]} = Tasks.pick(root, "c")
    assert reason =~ "waits for x to land"

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert [%{data: %{"task" => "1.1"}}] = events(loop, "skipped")

    File.rm_rf!(Path.join([root, "openspec", "changes", "x"]))
    assert {[%{id: "1.1"}, %{id: "1.2"}], []} = Tasks.pick(root, "c")
  end

  @tag scenario: "coding-loop/FR-235/S3"
  test "coding-loop/FR-235/S3 a change whose tasks are all skipped ends waiting, not stalled", %{
    dir: dir
  } do
    root = root!(dir, ["1.1 (attended) Sign in", "1.2 {person: machine} Check it"])

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [])

    assert runs(loop) == []
    assert length(events(loop, "skipped")) == 2
    assert events(loop, "finish_gate") == []
  end
end
