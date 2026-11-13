# protects: coding-loop/FR-285 a session's total spend is bounded
# protects: coding-loop/FR-376 the spend cap counts each call once, by message id
defmodule Lagrange.Loop.SessionSpendTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Test.ScriptedAgent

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

  @tag scenario: "coding-loop/FR-376/S1"
  test "a call of several events counts once", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2]"
      )

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [90_000, 90_000, 90_000, 90_000],
          blocks: 3
        }
      ])

    [first] = ScriptedAgent.requests(script)
    assert first.halted
    assert [turn] = events(loop, "turn")
    assert turn.data["input"] == 270_000
    assert [%{data: %{"kind" => "total", "outcome" => "blocked"}}] = events(loop, "overflow")
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "blocked: task 1.1: "
    assert run.ask =~ "270000"
    assert run.ask =~ "200000"
  end

  @tag scenario: "coding-loop/FR-376/S2"
  test "a turn under the cap is not halted", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2]"
      )

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "done"}, calls: [90_000, 90_000], blocks: 3}
      ])

    [first] = ScriptedAgent.requests(script)
    refute first.halted
    assert events(loop, "overflow") == []
    assert [run] = runs(loop)
    assert run.state == :converged
  end
end
