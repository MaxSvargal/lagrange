# protects: coding-loop/FR-285 a session's total spend is bounded
defmodule Lagrange.Loop.SessionSpendTest do
  use Lagrange.Loop.Case, async: false

  @tag scenario: "coding-loop/FR-285/S1"
  test "a session over its total halts and parks blocked", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2]"
      )

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [90_000, 90_000, 90_000, 90_000, 90_000]}
      ])

    assert [turn] = events(loop, "turn")
    assert turn.data["input"] == 270_000
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "blocked: task 1.1: "
    assert run.ask =~ "270000"
    assert run.ask =~ "200000"
  end
end
