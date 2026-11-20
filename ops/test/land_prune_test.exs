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
end
