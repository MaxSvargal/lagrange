# protects: coding-loop/FR-2104 a change starts on the tasks its unmet dependencies do not hold
defmodule Lagrange.Loop.HeldTaskStartTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Tasks

  defp b, do: planned("status: approved\n", %{tasks: tasks(["1.1 Ledger in `lib/b/ledger.ex`"])})

  defp c,
    do:
      planned("status: approved\ndepends_on: [b]\n", %{
        tasks: tasks(["1.1 Form in `lib/c/form.ex`", "1.2 Post through `lib/b/ledger.ex`"])
      })

  test "coding-loop/FR-2104/S1 the watch starts a change with a free task and its loop skips the held one",
       %{dir: dir} do
    root = repo!(dir, %{"b" => b(), "c" => c()})

    assert tick(root).start |> List.flatten() |> Enum.sort() == ["b", "c"]

    assert {[%{id: "1.1"}], [{%{id: "1.2"}, reason}]} = Tasks.pick(root, "c")
    assert reason == "held by its dependency b, which has not landed"
  end

  test "coding-loop/FR-2104/S2 a dependency in the loop's own line holds no task", %{dir: dir} do
    root = repo!(dir, %{"b" => b(), "c" => c()})

    assert {[%{id: "1.1"}, %{id: "1.2"}], []} = Tasks.pick(root, "c", line: ["b", "c"])
  end

  test "coding-loop/FR-2104/S3 a change whose every task is held waits", %{dir: dir} do
    held = planned("status: approved\ndepends_on: [b]\n", %{tasks: tasks(["1.1 Unnamed work"])})
    root = repo!(dir, %{"b" => b(), "c" => held})

    decision = tick(root)

    assert decision.start == [["b"]]
    assert {"c", "waiting on b"} in decision.waiting
  end
end
