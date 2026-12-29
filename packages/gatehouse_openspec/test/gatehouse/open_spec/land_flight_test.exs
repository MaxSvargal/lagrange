defmodule Gatehouse.OpenSpec.LandFlightTest do
  # protects: coding-loop/FR-1890 - a hotfix sharing no path with a train in flight keeps the flight
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land.{Store, Train}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @shared Enum.map_join(1..9, &"line #{&1}\n")

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    put(main, "lib/a.ex", @shared)
    git_init(main)
    commit(main, "init")

    git(main, ["branch", "lane/a", "main"])
    lane = Path.join(dir, "wt-a")
    git(main, ["worktree", "add", "-q", lane, "lane/a"])
    put(lane, "lib/a.ex", "changed\n" <> @shared)
    put(lane, "docs/x/one.md", "one\n")
    commit(lane, "Change a")
    head = rev(lane, "HEAD")
    git(main, ["worktree", "remove", lane])

    entry = %{"branch" => "lane/a", "head" => head, "queued" => "2026-11-29T03:00:00Z"}

    {:ok, train} =
      Train.form(main, [entry], base: "main", name: "t1", dir: Path.join(dir, "trains"))

    {:ok, main: main, train: train, log: Path.join(dir, "land"), old: rev(main, "main")}
  end

  defp rev(dir, ref) do
    {out, 0} = System.cmd("git", ["-C", dir, "rev-parse", ref])
    String.trim(out)
  end

  defp hotfix(main, path, text \\ "hotfix\n") do
    put(main, path, text)
    commit(main, "Hotfix " <> path)
    rev(main, "main")
  end

  defp keep(main, train, old, new, log),
    do: Train.keep(main, train, {old, new}, settings: Train.settings([]), log: log)

  defp merges(worktree) do
    {out, 0} = System.cmd("git", ~w(log --merges --format=%P), cd: worktree)
    out |> String.split("\n", trim: true) |> Enum.flat_map(&String.split/1)
  end

  @tag scenario: "coding-loop/FR-1890/S1"
  test "a disjoint hotfix keeps the flight", %{main: main, train: train, log: log, old: old} do
    new = hotfix(main, "openspec/changes/x/proposal.md")

    assert {:kept, row} = keep(main, train, old, new, log)
    assert row["old_base"] == old
    assert row["new_base"] == new
    assert new in merges(train.worktree)

    assert [%{"outcome" => "flight_kept", "old_base" => ^old, "new_base" => ^new}] =
             Store.outcomes(log, 10)
  end

  @tag scenario: "coding-loop/FR-1890/S2"
  test "a shared path requeues though it merges cleanly", %{
    main: main,
    train: train,
    log: log,
    old: old
  } do
    head = rev(train.worktree, "HEAD")
    new = hotfix(main, "lib/a.ex", @shared <> "hotfix\n")

    assert {:requeue, "base moved"} = keep(main, train, old, new, log)
    assert rev(train.worktree, "HEAD") == head
    assert Store.outcomes(log, 10) == []
  end

  @tag scenario: "coding-loop/FR-1890/S3"
  test "a failed merge requeues", %{main: main, train: train, log: log, old: old} do
    head = rev(train.worktree, "HEAD")
    new = hotfix(main, "lib/b.ex")
    put(train.worktree, "lib/b.ex", "untracked in the flight\n")

    assert {:requeue, "base moved"} = keep(main, train, old, new, log)
    assert rev(train.worktree, "HEAD") == head
    refute File.exists?(Path.join([main, ".git", "worktrees", "t1", "MERGE_HEAD"]))
    assert Store.outcomes(log, 10) == []
  end

  @tag scenario: "coding-loop/FR-1890/S3"
  test "a conflict of disjoint paths is aborted", %{main: main, train: train, log: log, old: old} do
    head = rev(train.worktree, "HEAD")
    new = hotfix(main, "docs/x")

    assert {:requeue, "base moved"} = keep(main, train, old, new, log)
    assert rev(train.worktree, "HEAD") == head
    refute File.exists?(Path.join([main, ".git", "worktrees", "t1", "MERGE_HEAD"]))
  end

  test "keep_flight: false requeues every base move", %{
    main: main,
    train: train,
    log: log,
    old: old
  } do
    new = hotfix(main, "openspec/changes/x/proposal.md")
    settings = Train.settings(keep_flight: false)

    assert {:requeue, "base moved"} =
             Train.keep(main, train, {old, new}, settings: settings, log: log)
  end
end
