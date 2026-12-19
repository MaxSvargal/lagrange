# protects: coding-loop/FR-1934 a coder session invokes the product's skill in
# its first prompt only; a later task of the batch names the change and the
# task without invoking the skill again.
defmodule Lagrange.Loop.BatchSkillOnceTest do
  use Lagrange.Loop.Case, async: true

  @skill %{
    ".claude/skills/openspec-apply-change/SKILL.md" => "---\nname: openspec-apply-change\n---\n"
  }

  @tag scenario: "coding-loop/FR-1934/S1"
  test "the second task of a batch names the change and task and does not invoke the skill", %{
    dir: dir
  } do
    root =
      repo!(dir, %{"chg" => %{tasks: tasks(["1.1 One", "1.2 Two"]), files: @skill}},
        config: "[session_tokens: 220_000]"
      )

    {{:ok, :converged, _}, script} =
      run_loop(root, ["chg"], [
        %{write: %{"lib/a.ex" => "a"}, calls: [40_000, 60_000]},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first, second] = ScriptedAgent.requests(script)
    assert first.session == second.session
    assert first.prompt =~ "/openspec-apply-change chg 1.1"
    refute second.prompt =~ "/openspec-apply-change"
    assert second.prompt =~ "\nChange: chg\n"
    assert second.prompt =~ "\nTasks: 1.2\n"
    assert second.prompt =~ "Role: coder"
  end

  test "a repair turn and the next task in the same session do not invoke the skill again", %{
    dir: dir
  } do
    root =
      repo!(dir, %{"chg" => %{tasks: tasks(["1.1 One", "1.2 Two"]), files: @skill}},
        config: "[session_tokens: 220_000]"
      )

    {{:ok, :converged, _}, script} =
      run_loop(root, ["chg"], [
        %{write: %{"lib/a.ex" => "RED 1"}},
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first | later] = ScriptedAgent.requests(script)
    assert first.prompt =~ "/openspec-apply-change chg 1.1"
    assert length(later) == 2

    for request <- later do
      assert request.session == first.session
      refute request.prompt =~ "/openspec-apply-change"
    end
  end
end
