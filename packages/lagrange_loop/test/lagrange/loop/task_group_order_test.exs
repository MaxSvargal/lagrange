defmodule Lagrange.Loop.TaskGroupOrderTest do
  # protects: coding-loop/FR-617 a task waits for the earlier groups of its tasks.md unless its marker says otherwise
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Plan, Schedule, Tasks}

  defp text(three) do
    """
    ## 1. Seam

    - [ ] 1.1 Edit `lib/a.ex` {tokens: 1000}

    ## 2. Wave

    - [ ] 2.1 Edit `lib/b.ex` {tokens: 1000}

    ## 3. Wave

    - [ ] 3.1 Edit `lib/c.ex` #{three}{tokens: 1000}

    ## 4. Last

    - [ ] 4.1 Edit `lib/d.ex` {tokens: 1000}
    """
  end

  defp ids(tasks), do: Enum.map(tasks, & &1.id)

  @tag scenario: "coding-loop/FR-617/S1"
  test "coding-loop/FR-617/S1 a later wave waits for the first", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: text("")}})
    open = Tasks.open(root, "c")

    assert ids(Schedule.ready(open)) == ["1.1"]
    assert ids(Schedule.ready(Enum.drop(open, 1))) == ["2.1"]
    assert ids(Schedule.ready(Enum.drop(open, 3))) == ["4.1"]
  end

  @tag scenario: "coding-loop/FR-617/S2"
  test "coding-loop/FR-617/S2 a marker opts a task out of the group order", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: text("{after: 1.1} ")}})
    open = Tasks.open(root, "c")

    assert ids(Schedule.ready(Enum.drop(open, 1))) == ["2.1", "3.1"]
    assert Plan.text(root, ["c"]) =~ "c 4.1 waits on group 3"
  end

  @tag scenario: "coding-loop/FR-617/S2"
  test "coding-loop/FR-617/S2 after none means no group dependency", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: text("{after: none} ")}})

    assert ids(Schedule.ready(Tasks.open(root, "c"))) == ["1.1", "3.1"]
  end
end
