# protects: coding-loop/FR-430 a task marked {hold: R} or {skip: R} is not run
defmodule Lagrange.Loop.TaskMarkerTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Status, Tasks}

  defp root!(dir, lines), do: repo!(dir, %{"c" => %{tasks: tasks(lines)}})

  defp skipped(loop),
    do: Map.new(events(loop, "skipped"), &{&1.data["task"], &1.data["reason"]})

  @tag scenario: "coding-loop/FR-430/S1"
  test "coding-loop/FR-430/S1 a hold is a barrier", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two {hold: review the schema first}", "1.3 Three"])

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert Enum.map(runs(loop), & &1.task) == ["1.1"]
    assert %{"1.2" => held, "1.3" => behind} = skipped(loop)
    assert held =~ "review the schema first"
    assert behind =~ "behind the hold of 1.2"
    assert Status.report(root) =~ "c 1.2: held by its marker"
  end

  @tag scenario: "coding-loop/FR-430/S2"
  test "coding-loop/FR-430/S2 a skip is a gap", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two {skip: needs the vendor's key}", "1.3 Three"])

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/c.ex" => "c"}}
      ])

    assert Enum.map(runs(loop), & &1.task) == ["1.1", "1.3"]
    assert %{"1.2" => reason} = skipped(loop)
    assert reason =~ "needs the vendor's key"
    assert events(loop, "finish_gate") == []
  end

  @tag scenario: "coding-loop/FR-430/S3"
  test "coding-loop/FR-430/S3 a marker removed on the loop branch still holds", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two {hold: x}"])
    base = git!(root, ["rev-parse", "HEAD"])

    git!(root, ["checkout", "-q", "-b", "loop/c"])
    write!(root, "openspec/changes/c/tasks.md", tasks(["1.1 One", "1.2 Two"]))
    git!(root, ["commit", "-q", "-am", "Drop the marker"])

    assert {[%{id: "1.1"}], [{%{id: "1.2"}, reason}]} = Tasks.pick(root, "c", base: base)
    assert reason =~ "on the base: x"
    assert {[%{id: "1.1"}, %{id: "1.2"}], []} = Tasks.pick(root, "c")
  end
end
