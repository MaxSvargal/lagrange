defmodule Ops.LandPruneTest do
  # protects: after a pushed landing the worktrees of the landed branches go and no other worktree does (testing/FR-1340)
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    out
  end

  defp lane(main, dir, name) do
    path = Path.join([dir, "wt", name])
    git(main, ["worktree", "add", "-q", "-b", name, path])
    File.write!(Path.join(path, name <> ".txt"), name)
    git(path, ["add", "."])
    git(path, ["commit", "-q", "-m", name])
    path
  end

  test "prune removes the worktrees of the landed branches only", %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    File.mkdir_p!(main)
    git(main, ["init", "-q", "--initial-branch=main"])
    git(main, ["commit", "-q", "--allow-empty", "-m", "init"])
    landed = lane(main, dir, "landed")
    other = lane(main, dir, "other")
    git(main, ["merge", "-q", "--no-ff", "-m", "land", "landed"])
    git(main, ["merge", "-q", "--no-ff", "-m", "land", "other"])

    lines = Ops.Land.prune(main, ["landed"])

    refute File.exists?(landed)
    assert File.exists?(other)
    assert Enum.any?(lines, &(&1 =~ "removed #{landed}"))
  end

  @tag scenario: "coding-loop/FR-10016/S1"
  test "a landed branch moves to refs/archive on origin; one with work main lacks stays",
       %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    git(dir, ["init", "-q", "--bare", "--initial-branch=main", origin])
    main = Path.join(dir, "repo")
    git(dir, ["clone", "-q", origin, main])
    git(main, ["commit", "-q", "--allow-empty", "-m", "init"])
    git(main, ["push", "-q", "origin", "main"])

    paths =
      for name <- ["x", "y"], into: %{} do
        path = lane(main, dir, name)
        git(main, ["branch", "-q", "-m", name, "lane/" <> name])
        git(main, ["push", "-q", "origin", "lane/" <> name])
        {name, path}
      end

    git(main, ["merge", "-q", "--no-ff", "-m", "land", "lane/x", "lane/y"])
    git(main, ["push", "-q", "origin", "main"])
    File.write!(Path.join(paths["y"], "more.txt"), "more")
    git(paths["y"], ["add", "."])
    git(paths["y"], ["commit", "-q", "-m", "more"])
    git(main, ["push", "-q", "origin", "lane/y"])
    x = String.trim(git(main, ["rev-parse", "lane/x"]))

    lines = Ops.Land.prune(main, ["lane/x", "origin/lane/y"])

    refs = git(main, ["ls-remote", "origin"])
    assert refs =~ "#{x}\trefs/archive/lane/x"
    refute refs =~ "refs/heads/lane/x"
    assert refs =~ "refs/heads/lane/y"
    refute refs =~ "refs/archive/lane/y"
    assert "archived lane/x at #{x} as refs/archive/lane/x" in lines
    assert "lane/y not archived: origin's lane/y is not on main" in lines
  end
end
