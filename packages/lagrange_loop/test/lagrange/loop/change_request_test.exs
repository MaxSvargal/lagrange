defmodule Lagrange.Loop.ChangeRequestTest do
  # protects: a change request parks only its task with an ask naming the
  # file, and the answer resumes that task's own session with it.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Runner

  @scr "openspec/changes/c/scr/001-the-contract-is-wrong.md"

  defp root!(dir),
    do:
      repo!(dir, %{
        "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
      })

  defp steps,
    do: [
      %{write: %{"lib/a.ex" => "wip", @scr => "evidence: the test fails"}},
      %{write: %{"lib/b.ex" => "b"}}
    ]

  @tag scenario: "coding-loop/FR-005/S1"
  test "a change request parks its task and the next task runs", %{dir: dir} do
    {{:ok, :waiting, loop}, _} = run_loop(root!(dir), ["c"], steps())

    [first, second] = runs(loop)
    assert {first.task, first.state} == {"2.1", :waiting}
    assert first.ask =~ @scr
    assert {second.task, second.state} == {"2.2", :converged}
  end

  @tag scenario: "coding-loop/FR-005/S2"
  test "the answer resumes the task's own session with the answer and the file", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], steps() ++ [%{write: %{"lib/a.ex" => "a"}}])

    [parked, _] = runs(loop)

    {:ok, :converged} =
      Runner.answer(root, String.slice(parked.id, 0, 8), "keep the contract; use sku",
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: fn d, _g, _b, _o -> check(d) end
      )

    [first, _, answer] = ScriptedAgent.requests(script)
    assert answer.resume == first.session
    assert answer.prompt =~ "keep the contract; use sku"
    assert answer.prompt =~ @scr
    assert [%{data: %{"answer" => "keep the contract; use sku"}}] = events(loop, "answered")
  end
end
