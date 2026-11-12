# protects: coding-loop/FR-289 a task whose check already passes is told so
defmodule Lagrange.Loop.PassingStartTest do
  use Lagrange.Loop.Case, async: false

  @passes "The task's check already passes with nothing failing"

  defp red_until_written(wt, _gate, _base, _opts) do
    if File.exists?(Path.join(wt, "lib/a.ex")) do
      check(wt)
    else
      %{check(wt) | passed: false, failing: ["test"]}
    end
  end

  @tag scenario: "coding-loop/FR-289/S1"
  test "a passing start check is named in the first prompt", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {{:ok, :converged, _}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    [first] = ScriptedAgent.requests(script)
    assert first.prompt =~ @passes
    assert first.prompt =~ "name what is still missing"
  end

  test "a failing start check is not called passing", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: &red_until_written/4)

    [first] = ScriptedAgent.requests(script)
    refute first.prompt =~ @passes
  end
end
