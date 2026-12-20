# protects: coding-loop/FR-10470 a task whose last two coder turns edited nothing on the same tree
# gets no third turn: the run waits on an ask naming both notes, and its answer starts the turn.
defmodule Lagrange.Loop.NoThirdIdleTurnTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @finding %{step: "credo", file: "lib/a.ex", line: 1, message: "still red", fix: nil}

  defp red(dir, _gate, _base, _opts),
    do: %{check(dir) | passed: false, findings: [@finding], failing: ["credo"]}

  defp idle(n), do: %{note: %{"done" => "read lib/a.ex #{n}", "fragile" => "", "next" => ""}}

  defp answer(root, run, steps) do
    script = ScriptedAgent.start(List.wrap(steps))

    result =
      Runner.answer(root, String.slice(run.id, 0, 8), "start again",
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: &red/4
      )

    {result, length(ScriptedAgent.requests(script))}
  end

  defp first_run(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Fix `lib/a.ex`"])}})
    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], [idle(1)], check: &red/4)
    assert length(ScriptedAgent.requests(script)) == 1
    {root, loop}
  end

  @tag scenario: "coding-loop/FR-10470/S1"
  test "two turns with no edit on one tree park the third with an ask naming both notes",
       %{dir: dir} do
    {root, loop} = first_run(dir)
    [run] = runs(loop)

    assert {{:ok, :waiting}, 1} = answer(root, run, idle(2))
    assert {{:ok, :waiting}, 0} = answer(root, run, idle(3))

    [run] = runs(loop)
    assert run.ask =~ "the last two coder turns edited nothing on tree"
    assert run.ask =~ "read lib/a.ex 1; session"
    assert run.ask =~ "read lib/a.ex 2)"

    assert {{:ok, :waiting}, 1} = answer(root, run, idle(4))
  end

  @tag scenario: "coding-loop/FR-10470/S2"
  test "a turn that edits keeps the next turn", %{dir: dir} do
    {root, loop} = first_run(dir)
    [run] = runs(loop)

    assert {{:ok, :waiting}, 1} =
             answer(root, run, Map.put(idle(2), :write, %{"lib/b.ex" => "b"}))

    [run] = runs(loop)
    assert {{:ok, :waiting}, 1} = answer(root, run, idle(4))
  end
end
