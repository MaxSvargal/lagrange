# protects: coding-loop/FR-382 an answer hands a base or kept-diff conflict to its coder's turn, and parks again with the tree reset when the turn leaves it
defmodule Lagrange.Loop.AnswerConflictTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Git, Runner}
  alias Lagrange.Loop.Store.TaskRun

  @scr "openspec/changes/c/scr/001-needs-the-base.md"

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp parked_run(loop), do: Enum.find(runs(loop), &(&1.state == :waiting))

  defp answer(root, run, script, text \\ "go on") do
    Runner.answer(root, String.slice(run.id, 0, 8), text,
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )
  end

  defp tree_seen(test, r) do
    send(
      test,
      {:turn, r.prompt, File.read!(Path.join(r.cwd, "lib/app.ex")),
       git!(r.cwd, ["diff", "--cached", "--name-only"])}
    )
  end

  defp merge_conflict!(dir, answer_step) do
    root =
      repo!(dir, %{
        "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/app.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
      })

    steps = [
      %{write: %{"lib/app.ex" => "loop side\n"}},
      %{write: %{"lib/b.ex" => "wip", @scr => "evidence: needs the base"}},
      answer_step
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    wt = worktree(loop)
    head = git!(wt, ["rev-parse", "HEAD"])
    landed = land!(root, "lib/app.ex", "main side\n")
    {root, loop, script, wt, head, landed}
  end

  @tag scenario: "coding-loop/FR-382/S1"
  test "the coder resolves a conflicting merge and the task closes", %{dir: dir} do
    test = self()

    resolve = %{
      write: %{"lib/b.ex" => "b"},
      run: fn r ->
        send(
          test,
          {:prompt, r.prompt, git!(r.cwd, ["rev-parse", "-q", "--verify", "MERGE_HEAD"])}
        )

        write!(r.cwd, "lib/app.ex", "both sides\n")
        git!(r.cwd, ["add", "lib/app.ex"])
        git!(r.cwd, ["commit", "-q", "--no-edit"])
        ref = parked_run_ref(r.prompt)
        git!(r.cwd, ["cherry-pick", "--no-commit", ref])
        git!(r.cwd, ["reset", "-q"])
      end
    }

    {root, loop, script, _wt, _head, landed} = merge_conflict!(dir, resolve)
    run = parked_run(loop)

    assert {:ok, :converged} = answer(root, run, script, "merge the base and resolve")

    assert_received {:prompt, prompt, merging}
    assert merging == landed
    assert prompt =~ "lib/app.ex"
    assert prompt =~ "merge the base and resolve"
    assert prompt =~ run.ref

    parents = git!(root, ["log", "--merges", "--format=%P", "main..#{branch(loop)}"])
    assert parents =~ landed
    assert [%{data: %{"paths" => ["lib/app.ex"]}}] = events(loop, "base_conflict")
    assert Ash.get!(TaskRun, run.id).state == :converged
    assert git!(root, ["show", "#{branch(loop)}:lib/b.ex"]) == "b"
  end

  @tag scenario: "coding-loop/FR-382/S2"
  test "a turn that leaves the merge parks the run again, the tree back at its head",
       %{dir: dir} do
    {root, loop, script, wt, head, _landed} =
      merge_conflict!(dir, %{write: %{"lib/b.ex" => "b"}})

    run = parked_run(loop)

    assert {:ok, :waiting} = answer(root, run, script)

    assert length(ScriptedAgent.requests(script)) == 3
    again = Ash.get!(TaskRun, run.id)
    assert again.state == :waiting
    assert again.ask =~ "lib/app.ex"
    assert again.ask =~ "main"
    assert again.ref == run.ref
    assert git!(wt, ["rev-parse", "HEAD"]) == head
    assert Git.commit(wt, "MERGE_HEAD") == nil
    assert Git.changed(wt) == []
    assert git!(wt, ["show", "#{run.ref}:lib/b.ex"]) == "wip"
  end

  @tag scenario: "coding-loop/FR-382/S3"
  test "a base that conflicts with the kept diff hands the markers to the answer's turn",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
      })

    test = self()

    steps = [
      %{write: %{"lib/app.ex" => "wip\n", @scr => "evidence: needs the base"}},
      %{write: %{"lib/b.ex" => "b"}},
      %{write: %{"lib/app.ex" => "wip\n", "lib/a.ex" => "a"}, run: &tree_seen(test, &1)}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    run = parked_run(loop)
    land!(root, "lib/app.ex", "main side\n")

    assert {:ok, :converged} = answer(root, run, script)

    assert_received {:turn, prompt, app, staged}
    assert prompt =~ "lib/app.ex"
    assert app =~ "<<<<<<< "
    assert app =~ ">>>>>>> "
    assert staged == ""
    assert [_] = events(loop, "base_merged")
    assert [%{data: %{"paths" => ["lib/app.ex"]}}] = events(loop, "base_conflict")
    assert Ash.get!(TaskRun, run.id).state == :converged
    wt = worktree(loop)
    assert git!(wt, ["show", "#{run.ref}:lib/app.ex"]) == "wip"
  end

  @tag scenario: "coding-loop/FR-382/S4"
  test "a kept diff that conflicts with its own branch goes to the answer's turn", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/app.ex`"])}})
    test = self()

    steps = [
      %{write: %{"lib/app.ex" => "wip\n", @scr => "evidence"}},
      %{write: %{"lib/app.ex" => "wip\n"}, run: &tree_seen(test, &1)}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    run = parked_run(loop)
    wt = worktree(loop)
    write!(wt, "lib/app.ex", "a person's line\n")
    git!(wt, ["commit", "-q", "-am", "a person's commit"])

    assert {:ok, :converged} = answer(root, run, script)

    assert_received {:turn, prompt, app, _staged}
    assert prompt =~ "lib/app.ex"
    assert app =~ "<<<<<<< "
    assert events(loop, "base_merged") == []
    assert [%{data: %{"paths" => ["lib/app.ex"]}}] = events(loop, "base_conflict")
    assert Ash.get!(TaskRun, run.id).state == :converged
  end

  defp parked_run_ref(prompt) do
    [ref] = Regex.run(~r{refs/loop/\S+?(?=[`\s])}, prompt)
    ref
  end
end
