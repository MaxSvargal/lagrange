# protects: coding-loop/FR-283 an answer to an overflow starts a new session from the continue prompt
defmodule Lagrange.Loop.OverflowAnswerTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Runner

  @tag scenario: "coding-loop/FR-283/S1"
  test "continue after an overflow resumes no session", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot", "1.2 Then"])}},
        config: "[session_tokens: 220_000, soft_share: 0.8]"
      )

    note = %{
      "partial" => true,
      "done" => "half the lot",
      "not_done" => "the other half",
      "learned" => "lots are keyed by sku",
      "fragile" => "nothing",
      "next" => "write the rest"
    }

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 181_000], soft_note: note},
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    [run | _] = runs(loop)
    assert run.ask =~ "overflow: choose continue"

    opts = [
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end
    ]

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(run.id, 0, 8), "continue: keep the sku keys", opts)

    [first, _, again] = ScriptedAgent.requests(script)
    assert again.resume == nil
    refute again.session == first.session
    assert again.prompt =~ "the other half"
    assert again.prompt =~ "keep the sku keys"
    assert again.prompt =~ "Continue from it."
  end
end
