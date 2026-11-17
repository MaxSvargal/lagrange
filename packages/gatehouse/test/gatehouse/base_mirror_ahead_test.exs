defmodule Gatehouse.BaseMirrorAheadTest do
  @moduledoc "A base ahead of or diverged from its mirror is refused (`testing/FR-1320`)."
  # protects: a prepush never judges its steps against a mirror the base has left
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
  # second clone `other` that can move the remote.
  setup %{tmp_dir: tmp} do
    remote = Path.join(tmp, "remote.git")
    work = Path.join(tmp, "work")
    other = Path.join(tmp, "other")
    git!(tmp, ["init", "-q", "--bare", "-b", "main", remote])
    git!(tmp, ["clone", "-q", remote, work])
    git!(work, ["checkout", "-q", "-B", "main"])
    commit!(work, "old")
    git!(work, ["push", "-q", "-u", "origin", "main"])
    git!(tmp, ["clone", "-q", remote, other])
    %{work: work, other: other}
  end

  # `n` local commits on main that the remote lacks, then HEAD on `land`.
  defp ahead!(work, n) do
    for i <- 1..n, do: commit!(work, "local#{i}")
    git!(work, ["checkout", "-q", "-b", "land"])
  end

  @tag scenario: "testing/FR-1320/S1"
  test "a base ahead of its mirror is refused with refs, shas, counts and the fix", %{work: work} do
    ahead!(work, 5)
    local = git!(work, ["rev-parse", "main"])
    up = git!(work, ["rev-parse", "origin/main"])

    {micros, result} = :timer.tc(fn -> Base.mirror(work, fetch_age: 30, ahead_ok: false) end)

    assert {:error, text} = result
    assert micros < 10_000_000
    assert text =~ "main" and text =~ "origin/main"
    assert text =~ String.slice(local, 0, 9) and text =~ String.slice(up, 0, 9)
    assert text =~ "5 commits in origin/main..main, 0 in main..origin/main"
    assert text =~ "git branch --set-upstream-to=origin/main main"
  end

  @tag scenario: "testing/FR-1320/S2"
  test "a diverged base is refused with both counts", %{work: work, other: other} do
    ahead!(work, 3)
    commit!(other, "r1")
    commit!(other, "r2")
    git!(other, ["push", "-q", "origin", "main"])
    git!(work, ["fetch", "-q", "origin"])

    assert {:error, text} = Base.mirror(work, fetch_age: 30, ahead_ok: false)
    assert text =~ "diverged from origin/main"
    assert text =~ "3 commits in origin/main..main, 2 in main..origin/main"
  end

  @tag scenario: "testing/FR-1320/S3"
  test "the base branch checked out is the landing", %{work: work} do
    for i <- 1..4, do: commit!(work, "local#{i}")

    assert {:ok, %{ref: "origin/main"}} = Base.mirror(work, fetch_age: 30, ahead_ok: false)
  end

  @tag scenario: "testing/FR-1320/S4"
  test "the owner holds main ahead on purpose and the run says so", %{work: work} do
    ahead!(work, 5)
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    assert {:ok, %{ref: "origin/main"}} = Base.mirror(work, fetch_age: 30, ahead_ok: true)
    assert_received {:mix_shell, :info, [line]}
    assert line =~ "5 commits ahead of origin/main" and line =~ "main"
  end

  @tag scenario: "testing/FR-1320/S4"
  test "an ahead_ok base that diverged is still refused", %{work: work, other: other} do
    ahead!(work, 1)
    commit!(other, "r1")
    git!(other, ["push", "-q", "origin", "main"])
    git!(work, ["fetch", "-q", "origin"])

    assert {:error, _text} = Base.mirror(work, fetch_age: 30, ahead_ok: true)
  end

  @tag scenario: "testing/FR-1320/S5"
  test "equal refs pass on a lane without a refusal line", %{work: work} do
    git!(work, ["checkout", "-q", "-b", "land"])
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    assert {:ok, %{ref: "origin/main"}} = Base.mirror(work, fetch_age: 30, ahead_ok: false)
    refute_received {:mix_shell, _, _}
  end

  @tag scenario: "testing/FR-1320/S6"
  test "a behind base keeps the FR-1234 refusal", %{work: work, other: other} do
    commit!(other, "r1")
    git!(other, ["push", "-q", "origin", "main"])

    assert {:behind, _local, _up, text} = Base.mirror(work, fetch_age: 7200)
    refute text =~ "commits in"
  end
end
