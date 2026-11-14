defmodule Gatehouse.OpenSpec.LaneDoneTest do
  # protects: a landed lane's worktree and branch are removed, an unmerged one never (coding-loop/FR-257)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.LaneDone

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    main = Path.join(dir, "repo")
    File.mkdir_p!(main)
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git_init(main)
    git(main, ["remote", "add", "origin", origin])
    put(main, "README", "x")
    commit(main, "init")
    git(main, ["push", "-q", "origin", "main"])

    for name <- ["one", "two"] do
      wt = Path.join(dir, "repo-wt/" <> name)
      git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, wt, "main"])
      put(wt, name <> ".txt", name)
      commit(wt, "add " <> name)
    end

    git(main, ["merge", "-q", "--no-edit", "lane/one"])
    git(main, ["push", "-q", "origin", "main"])
    git(main, ["fetch", "-q", "origin"])

    {:ok, main: main, lanes: Path.join(dir, "repo-wt")}
  end

  @tag scenario: "coding-loop/FR-257/S1"
  test "a lane merged into origin/main loses its worktree and branch", ctx do
    assert {:ok, path} = LaneDone.remove(ctx.main, "one")
    assert path == Path.join(ctx.lanes, "one")
    refute File.exists?(path)
    refute branch?(ctx.main, "lane/one")
    assert branch?(ctx.main, "lane/two")
  end

  @tag scenario: "coding-loop/FR-257/S2"
  test "an unmerged lane is refused with its commits and nothing is removed", ctx do
    assert {:error, message} = LaneDone.remove(ctx.main, "two")
    assert message =~ "lane/two has commits origin/main lacks"
    assert message =~ "add two"
    assert message =~ "nothing removed"
    assert File.read!(Path.join(ctx.lanes, "two/two.txt")) == "two"
    assert branch?(ctx.main, "lane/two")
  end

  defp branch?(root, branch) do
    match?(
      {_, 0},
      System.cmd("git", ["-C", root, "show-ref", "--verify", "--quiet", "refs/heads/" <> branch])
    )
  end
end
