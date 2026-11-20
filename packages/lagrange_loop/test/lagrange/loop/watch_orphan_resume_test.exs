defmodule Lagrange.Loop.WatchOrphanResumeTest do
  # protects: coding-loop/FR-381 a running run whose loop was orphaned keeps
  # its working tree under its ref and waits on an ask naming the owner that
  # ended, when its worktree exists, and fails when it does not.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}
  alias Lagrange.Loop.Worktree

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/a.ex`"])})}

  # A code loop of `c` owned by 4242, its worktree on the run's branch with
  # an uncommitted change to `lib/a.ex`, a task run `running` with no ask,
  # and the `orphaned` event the watch records when the owner is gone.
  defp orphan!(dir) do
    root = repo!(dir, @one)

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: "4242"},
        action: :start
      )

    short = String.slice(loop.id, 0, 8)
    branch = Worktree.branch("c", short)
    worktree = Path.join([Path.dirname(root), "worktrees", short])
    git!(root, ["worktree", "add", "-q", "-b", branch, worktree, "main"])
    loop = Ash.update!(loop, %{worktree: worktree}, action: :place)
    write!(worktree, "lib/a.ex", "half done")

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )

    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, kind: "orphaned", data: %{"owner" => "4242"}},
      action: :record
    )

    loop = Ash.update!(loop, %{outcome: :failed}, action: :finish)
    {root, loop, run, worktree}
  end

  @tag scenario: "coding-loop/FR-381/S5"
  test "an orphaned run is parked with its tree on the first tick", %{dir: dir} do
    {root, loop, run, worktree} = orphan!(dir)

    tick(root)

    parked = Ash.get!(TaskRun, run.id)
    assert parked.state == :waiting
    assert parked.ask =~ "owner 4242"
    assert parked.ref == "refs/loop/#{String.slice(run.id, 0, 8)}/1.1"
    assert git!(root, ["show", parked.ref <> ":lib/a.ex"]) == "half done"
    assert git!(worktree, ["status", "--porcelain"]) == ""

    assert [%{task_run_id: id, data: data}] = events(loop, "reaped")
    assert id == run.id
    assert data["to"] == "waiting"
    assert data["orphaned"] == true
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-381/S5"
  test "a run reaped again on a clean worktree keeps the tree already kept", %{dir: dir} do
    {root, _loop, run, worktree} = orphan!(dir)
    ref = "refs/loop/#{String.slice(run.id, 0, 8)}/1.1"
    {:ok, kept} = Worktree.keep(worktree, ref)

    tick(root)

    parked = Ash.get!(TaskRun, run.id)
    assert {parked.state, parked.ref} == {:waiting, ref}
    assert git!(root, ["rev-parse", ref]) == kept
    assert git!(root, ["show", ref <> ":lib/a.ex"]) == "half done"
  end

  @tag scenario: "coding-loop/FR-381/S7"
  test "an orphaned run with no worktree fails", %{dir: dir} do
    {root, loop, run, worktree} = orphan!(dir)
    git!(root, ["worktree", "remove", "--force", worktree])

    tick(root)

    assert Ash.get!(TaskRun, run.id).state == :failed
    assert [%{task_run_id: id, data: %{"to" => "failed"}}] = events(loop, "reaped")
    assert id == run.id
  end
end
