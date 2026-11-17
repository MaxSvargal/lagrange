defmodule Gatehouse.OpenSpec.LandPruneTest do
  # protects: a landing by the lander removes the finished worktrees of the branches it landed and never changes the landing's result or any other worktree (testing/FR-1340)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")
    {:ok, dir: dir, main: main}
  end

  defp lane(main, dir, name) do
    path = Path.join([dir, "wt", name])
    git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, path, "main"])
    put(path, name <> ".txt", name <> "\n")
    commit(path, "Add " <> name)
    path
  end

  defp pass(_step, _entry, _lane), do: :ok

  defp branches(main) do
    {out, 0} = System.cmd("git", ["branch", "--format=%(refname:short)"], cd: main)
    String.split(out, "\n", trim: true)
  end

  @tag scenario: "testing/FR-1340/S1"
  test "the landed lane's worktree and branch go, and the outcome names them", ctx do
    a = lane(ctx.main, ctx.dir, "a")
    assert {:ok, _} = Land.enqueue(a, "lane/a", change: "a")

    assert {:ok, [outcome]} = Land.run(ctx.main, steps: &pass/3)

    refute File.exists?(a)
    refute "lane/a" in branches(ctx.main)
    assert outcome["outcome"] == "landed"
    assert Enum.any?(outcome["pruned"], &(&1 =~ "removed #{a}"))
    assert Enum.any?(outcome["pruned"], &(&1 =~ "freed"))
    assert {0, text} = Land.command(ctx.main, ["status"], [])
    assert text =~ "removed #{a}"
  end

  @tag scenario: "testing/FR-1340/S2"
  test "an unclean landed worktree stays and the landing still succeeds", ctx do
    b = lane(ctx.main, ctx.dir, "b")
    assert {:ok, _} = Land.enqueue(b, "lane/b", change: "b")

    gate = fn _step, _entry, lane ->
      put(lane, "late.txt", "late\n")
      :ok
    end

    assert {:ok, [second]} = Land.run(ctx.main, steps: gate)
    assert second["outcome"] == "landed"
    assert File.exists?(Path.join(b, "late.txt"))
    assert "lane/b" in branches(ctx.main)
    assert Enum.any?(second["pruned"], &(&1 =~ "keep #{b}: unclean"))
  end

  @tag scenario: "testing/FR-1340/S3"
  test "a finished worktree of an earlier landing is not touched by this landing", ctx do
    old = lane(ctx.main, ctx.dir, "old")
    git(ctx.main, ["merge", "-q", "--no-ff", "-m", "land old", "lane/old"])
    b = lane(ctx.main, ctx.dir, "b")
    assert {:ok, _} = Land.enqueue(b, "lane/b", change: "b")

    assert {:ok, [_]} = Land.run(ctx.main, steps: &pass/3)

    refute File.exists?(b)
    assert File.exists?(old)
  end

  @tag scenario: "testing/FR-1340/S2"
  test "a prune that raises does not fail the landing", ctx do
    c = lane(ctx.main, ctx.dir, "c")
    assert {:ok, _} = Land.enqueue(c, "lane/c", change: "c")
    boom = fn _root, _opts -> raise "prune broke" end

    assert {:ok, [outcome]} = Land.run(ctx.main, steps: &pass/3, prune: boom)

    assert outcome["outcome"] == "landed"
    assert Enum.any?(outcome["pruned"], &(&1 =~ "prune failed: prune broke"))
    assert File.exists?(c)
  end
end
