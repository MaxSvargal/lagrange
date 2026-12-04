# protects: coding-loop/FR-381 an answer that fails after it resumed the run returns the run to waiting with its ask and ref, names the failed step in one line and loses no uncommitted change
defmodule Lagrange.Loop.AnswerResumeFaultTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner
  alias Lagrange.Loop.Store.TaskRun

  @scr "openspec/changes/c/scr/001-why.md"

  @tag scenario: "coding-loop/FR-381/S4"
  test "a dirty tree stops the answer with the run waiting and the change kept", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/app.ex`"])}},
        config: "[answer_keeps_uncommitted: false]"
      )

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/app.ex" => "wip\n", @scr => "evidence"}}])

    [parked] = runs(loop)
    wt = worktree(loop)
    write!(wt, "lib/app.ex", "a person's edit\n")

    assert {:error, line} =
             Runner.answer(root, String.slice(parked.id, 0, 8), "go on",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ -> check(d) end
             )

    refute line =~ "\n"
    assert line =~ "restore"
    assert line =~ parked.ref
    assert line =~ "lib/app.ex"
    assert length(ScriptedAgent.requests(script)) == 1

    run = Ash.get!(TaskRun, parked.id)
    assert {run.state, run.ask, run.ref} == {:waiting, parked.ask, parked.ref}
    assert File.read!(Path.join(wt, "lib/app.ex")) == "a person's edit\n"
  end
end
