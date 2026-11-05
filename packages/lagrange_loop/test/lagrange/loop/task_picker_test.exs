defmodule Lagrange.Loop.TaskPickerTest do
  # protects: the loop takes open tasks in tasks.md order and starts no run
  # for a task that waits on someone.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Tasks

  @tag scenario: "coding-loop/FR-002/S1"
  test "a waiting task is skipped and the next open task runs", %{dir: dir} do
    body = tasks(["1.1 Done already", "1.2 Ask the owner {operator: owner}", "1.3 Build it"])
    body = String.replace(body, "- [ ] 1.1", "- [x] 1.1")
    root = repo!(dir, %{"c" => %{tasks: body}})

    assert Enum.map(Tasks.open(root, "c"), & &1.id) == ["1.3"]

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert Enum.map(runs(loop), & &1.task) == ["1.3"]
  end

  test "a task's write set and estimate come from its text and the contract", %{dir: dir} do
    contract = """
    scenarios:
      - id: fixture-x/FR-001/S1
        test: test/x_test.exs
        app: stock
    """

    body = tasks(["1.1 Edit `lib/stock/lot.ex` for `fixture-x/FR-001/S1` {tokens: 50000}"])
    root = repo!(dir, %{"c" => %{tasks: body, contract: contract}})
    [task] = Tasks.open(root, "c")
    assert task.paths == ["lib/stock/lot.ex", "test/x_test.exs"]
    assert task.apps == ["stock"]
    assert task.estimate == 50_000
  end
end
