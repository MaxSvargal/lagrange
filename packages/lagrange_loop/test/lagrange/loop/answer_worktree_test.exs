# protects: coding-loop/FR-375 an answer to a run whose worktree a sweep removed adds it back from the branch, else the kept ref's parent, else the base, and the answer's turn starts
defmodule Lagrange.Loop.AnswerWorktreeTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @scr "openspec/changes/c/scr/001-why.md"

  defp parked!(dir) do
    test = self()

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}},
        gate_default: true
      )

    seen = fn req ->
      send(
        test,
        {:turn, req.prompt, req.cwd, File.read(Path.join(req.cwd, "lib/b.ex")),
         git!(req.cwd, ["rev-parse", "HEAD"]), git!(req.cwd, ["status", "--porcelain"])}
      )
    end

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}},
        %{run: seen, write: %{"lib/b.ex" => "b"}}
      ])

    run = Enum.find(runs(loop), &(&1.state == :waiting))
    wt = worktree(loop)
    tip = git!(root, ["rev-parse", run.branch])
    File.rm_rf!(wt)
    {root, loop, script, run, wt, tip}
  end

  defp answer(root, run, script) do
    Runner.answer(root, String.slice(run.id, 0, 8), "use the sku",
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end,
      prepare: false
    )
  end

  defp restored(loop) do
    assert [event] = events(loop, "worktree_restored")
    event.data
  end

  @tag scenario: "coding-loop/FR-375/S1"
  test "the branch survives: the worktree comes back on it and the turn starts", %{dir: dir} do
    {root, loop, script, run, wt, tip} = parked!(dir)

    assert {:ok, :converged} = answer(root, run, script)

    assert_received {:turn, prompt, ^wt, {:ok, "wip"}, ^tip, _}
    assert prompt =~ "use the sku"
    refute prompt =~ "earlier work is gone"
    assert File.dir?(wt)
    assert git!(wt, ["branch", "--show-current"]) == run.branch
    assert git!(root, ["merge-base", "--is-ancestor", tip, run.branch]) == ""
    assert %{"source" => "branch", "from" => branch} = restored(loop)
    assert branch == run.branch
  end

  @tag scenario: "coding-loop/FR-375/S2"
  test "only the kept ref survives: the branch comes back at its parent with the kept diff on the tree",
       %{dir: dir} do
    {root, loop, script, run, wt, _tip} = parked!(dir)
    parent = git!(root, ["rev-parse", run.ref <> "^"])
    git!(root, ["worktree", "prune"])
    git!(root, ["branch", "-D", run.branch])

    assert {:ok, :converged} = answer(root, run, script)

    assert_received {:turn, _prompt, ^wt, {:ok, "wip"}, ^parent, status}
    assert status =~ "lib/b.ex"
    assert git!(wt, ["branch", "--show-current"]) == run.branch
    assert git!(root, ["merge-base", "--is-ancestor", parent, run.branch]) == ""
    assert %{"source" => "ref", "from" => ref} = restored(loop)
    assert ref == run.ref
  end

  @tag scenario: "coding-loop/FR-375/S3"
  test "nothing survives: the worktree starts from the base and the prompt says the work is gone",
       %{dir: dir} do
    {root, loop, script, run, wt, _tip} = parked!(dir)
    base = git!(root, ["rev-parse", "main"])
    git!(root, ["worktree", "prune"])
    git!(root, ["branch", "-D", run.branch])
    git!(root, ["update-ref", "-d", run.ref])

    assert {:ok, :converged} = answer(root, run, script)

    assert_received {:turn, prompt, ^wt, {:error, :enoent}, ^base, _}
    assert prompt =~ "use the sku"
    assert prompt =~ "earlier work is gone"
    assert git!(wt, ["branch", "--show-current"]) == run.branch
    assert git!(root, ["merge-base", "--is-ancestor", base, run.branch]) == ""
    assert %{"source" => "base", "from" => "main"} = restored(loop)
  end

  @tag scenario: "coding-loop/FR-375/S1"
  test "what an earlier delivery left in the worktree is kept under a ref and the answer reaches its run",
       %{dir: dir} do
    {root, loop, script, run, wt, tip} = parked!(dir)
    git!(root, ["worktree", "prune"])
    git!(root, ["worktree", "add", "-q", wt, run.branch])
    write!(wt, "lib/b.ex", "left by an earlier delivery")

    Ash.create!(
      Lagrange.Loop.Store.Event,
      %{
        loop_id: loop.id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: "answered",
        data: %{"task" => run.task, "answer" => "an earlier delivery"}
      },
      action: :record
    )

    assert {:ok, :converged} = answer(root, run, script)

    assert_received {:turn, _prompt, ^wt, {:ok, "wip"}, ^tip, _}
    assert [settled] = events(loop, "worktree_settled")
    ref = settled.data["ref"]
    assert git!(root, ["show", ref <> ":lib/b.ex"]) == "left by an earlier delivery"
  end
end
