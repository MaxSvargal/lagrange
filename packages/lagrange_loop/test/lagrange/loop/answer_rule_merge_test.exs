# protects: coding-loop/FR-364 an answer whose base merge conflicts only on paths a rule resolves is merged by the runner, and its turn gets no conflict to resolve
defmodule Lagrange.Loop.AnswerRuleMergeTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @scr "openspec/changes/c/scr/001-needs-the-base.md"

  setup %{dir: dir} do
    File.mkdir_p!(Path.join(dir, "verdicts"))
    :ok
  end

  @tag scenario: "coding-loop/FR-364/S1"
  @tag subject: "coding-loop/FR-364/S1/before-the-answers-turn"
  test "a moved main that conflicts on an append-only file is merged before the answer's turn",
       %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
        },
        files: %{"docs/measurements.md" => "m0\n"}
      )

    test = self()

    steps = [
      %{write: %{"lib/a.ex" => "a", "docs/measurements.md" => "m0\nloop\n"}},
      %{write: %{"lib/b.ex" => "wip", @scr => "evidence: needs the base"}},
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn r ->
          send(test, {:turn, r.prompt, File.read!(Path.join(r.cwd, "docs/measurements.md"))})
        end
      }
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    run = Enum.find(runs(loop), &(&1.state == :waiting))

    write!(root, ".gitattributes", "docs/measurements.md merge=union\n")
    write!(root, "docs/measurements.md", "m0\nmain\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land measurements"])

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(run.id, 0, 8), "go on",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _g, _b, _o -> check(d) end
             )

    assert_received {:turn, prompt, measurements}
    refute prompt =~ "conflicts with the branch"
    assert measurements =~ "loop"
    assert measurements =~ "main"

    assert [%{data: %{"rule" => "union", "paths" => ["docs/measurements.md"]}}] =
             events(loop, "rule_answered")

    assert events(loop, "base_conflict") == []
  end
end
