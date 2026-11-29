defmodule Lagrange.Loop.TurnEditedTest do
  # guards: a coder turn that writes files through Bash, calling no edit
  # tool, counts as a turn that edited, so the share of turns with no edit
  # (`coding-loop/FR-527`) counts only turns that left the tree as it was
  use Lagrange.Loop.Case, async: true

  test "a turn that moved the tree through Bash edited", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, calls: [{1000, ["Bash"]}]}])

    assert [%{data: %{"edited" => true, "tool_calls" => 1}}] = events(loop, "turn")
  end

  test "a turn that ran only Bash and left the tree as it was made no edit", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    {{:ok, _state, loop}, _} = run_loop(root, ["c"], [%{calls: [{1000, ["Bash"]}]}])

    assert [%{data: %{"edited" => false}} | _] = events(loop, "turn")
  end
end
