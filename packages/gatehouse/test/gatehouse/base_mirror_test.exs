defmodule Gatehouse.BaseMirrorTest do
  @moduledoc "A recorded verdict is judged against the mirror's base (`testing/FR-1234`)."
  # guards: Gatehouse.Base
  use ExUnit.Case, async: true

  alias Gatehouse.Base

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp commit!(dir, name) do
    File.write!(Path.join(dir, name), name)
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", name])
    git!(dir, ["rev-parse", "HEAD"])
  end

  # A bare remote, a checkout `work` whose `main` tracks `origin/main`, and a
  # second clone `other` that can move the remote ahead.
  setup %{tmp_dir: tmp} do
    remote = Path.join(tmp, "remote.git")
    work = Path.join(tmp, "work")
    other = Path.join(tmp, "other")
    git!(tmp, ["init", "-q", "--bare", "-b", "main", remote])
    git!(tmp, ["clone", "-q", remote, work])
    git!(work, ["checkout", "-q", "-B", "main"])
    old = commit!(work, "old")
    git!(work, ["push", "-q", "-u", "origin", "main"])
    git!(tmp, ["clone", "-q", remote, other])
    %{work: work, other: other, remote: remote, old: old}
  end

  defp advance!(%{other: other}) do
    new = commit!(other, "new")
    git!(other, ["push", "-q", "origin", "main"])
    new
  end

  @tag scenario: "testing/FR-1234/S1"
  test "a local main behind the fetched origin/main refuses, naming both commits",
       %{work: work, old: old} = ctx do
    new = advance!(ctx)

    assert {:behind, ^old, ^new, text} = Base.mirror(work, fetch_age: 7200)
    assert text =~ String.slice(old, 0, 9)
    assert text =~ String.slice(new, 0, 9)
    assert text =~ "git -C #{work} fetch"
    # main is checked out in `work`, so it moves there by a fast-forward
    assert text =~ "git -C #{work} merge --ff-only origin/main"
    refute text =~ "main:main"
  end

  @tag scenario: "testing/FR-1234/S1"
  test "a base branch checked out nowhere is updated by a fetch into it",
       %{work: work} = ctx do
    advance!(ctx)
    git!(work, ["checkout", "-q", "-b", "feature"])

    assert {:behind, _local, _up, text} = Base.mirror(work, fetch_age: 7200)
    assert text =~ "git -C #{work} fetch origin main:main"
    refute text =~ "merge --ff-only"
  end

  @tag scenario: "testing/FR-1234/S1"
  test "a base branch checked out in another worktree names that worktree",
       %{work: work, tmp_dir: tmp} = ctx do
    advance!(ctx)
    git!(work, ["checkout", "-q", "-b", "feature"])
    holder = Path.join(tmp, "holder")
    git!(work, ["worktree", "add", "-q", holder, "main"])

    assert {:behind, _local, _up, text} = Base.mirror(work, fetch_age: 7200)
    assert text =~ "git -C #{holder} merge --ff-only origin/main"
  end

  @tag scenario: "testing/FR-1234/S2"
  test "a fresh mirror is the base and the line names it", %{work: work, old: old} do
    assert {:ok, mirror} = Base.mirror(work, fetch_age: 30)
    assert %{ref: "origin/main", commit: ^old, branch: "main"} = mirror
    assert mirror.fetched =~ ~r/^\d\d:\d\d:\d\dZ$/

    line = Gatehouse.Config.with_scoped(:base_mirror, mirror, fn -> Base.describe(work) end)
    assert line =~ "origin/main"
    assert line =~ String.slice(old, 0, 9)
    assert line =~ "fetched #{mirror.fetched}"
  end

  @tag scenario: "testing/FR-1234/S2"
  test "a fetch older than ten minutes fetches again and sees the new commit",
       %{work: work} = ctx do
    advance!(ctx)

    assert {:behind, _local, _up, _text} = Base.mirror(work, fetch_age: 601)
    # the fetch just ran, and a fresh age does not fetch again
    assert {:behind, _local, _up, text} = Base.mirror(work, fetch_age: 30)
    assert text =~ "ahead of it"
  end

  @tag scenario: "testing/FR-1234/S3"
  test "an unreachable remote with an old last fetch refuses, naming the age",
       %{work: work, tmp_dir: tmp} do
    git!(work, ["remote", "set-url", "origin", Path.join(tmp, "gone.git")])

    assert {:error, text} = Base.mirror(work, fetch_age: 40 * 60)
    assert text =~ "40 minutes"
    assert text =~ "origin"
  end

  @tag scenario: "testing/FR-1234/S3"
  test "an unreachable remote is forgiven while the last fetch is fresh",
       %{work: work, tmp_dir: tmp} do
    git!(work, ["remote", "set-url", "origin", Path.join(tmp, "gone.git")])

    assert {:ok, %{ref: "origin/main"}} = Base.mirror(work, fetch_age: 120)
  end

  test "a base with no upstream is used as it is", %{work: work} do
    git!(work, ["branch", "--unset-upstream"])

    assert Base.mirror(work, fetch_age: 0) == {:ok, nil}

    line = Gatehouse.Config.with_scoped(:base_mirror, :none, fn -> Base.describe(work) end)
    assert line == "base: origin/main (from default), no mirror"
  end
end
