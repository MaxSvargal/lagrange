# protects: testing/FR-1232 the gates remove the hand-back trial worktrees of dead processes and the stale or orphaned shadows before their first step, and never a trial whose process lives
defmodule Gatehouse.ReapTempWorktreesTest do
  # Sync: node_cwd, app_env -- it sets TMPDIR and the reap flag, and runs the task from the fixture's directory.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @day 86_400

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "checkout")
    tmp = Path.join(dir, "tmp")
    File.mkdir_p!(Path.join(root, "lib"))
    File.mkdir_p!(tmp)
    File.write!(Path.join(root, "lib/a.ex"), "defmodule A, do: nil\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "user.name", "t"])
    git!(root, ["config", "user.email", "t@t"])
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "base"])

    old = System.get_env("TMPDIR")
    System.put_env("TMPDIR", tmp)
    Application.put_env(:gatehouse, :reap_worktrees, true)

    on_exit(fn ->
      Application.put_env(:gatehouse, :reap_worktrees, false)
      if old, do: System.put_env("TMPDIR", old), else: System.delete_env("TMPDIR")
    end)

    {:ok, root: root, tmp: tmp}
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  defp trial!(root, tmp, pid) do
    dir = Path.join(tmp, "gatehouse-handback-#{pid}-7")
    git!(root, ["worktree", "add", "-q", "--detach", dir, "HEAD"])
    dir
  end

  defp listed?(root, dir),
    do: git!(root, ["worktree", "list", "--porcelain"]) =~ "worktree #{dir}\n"

  # A hand-back that stops at its first check: uncommitted work in the lane.
  defp hand_back!(root) do
    File.write!(Path.join(root, "dirty.txt"), "x")

    capture_io(fn ->
      assert {:error, "hand-back refused" <> _} = Gatehouse.Handback.run(root, base: "main")
    end)
  end

  defp age!(path, days), do: File.touch!(path, System.os_time(:second) - days * @day)

  @tag scenario: "testing/FR-1232/S1"
  test "a trial left by a killed run goes when a hand-back starts", %{root: root, tmp: tmp} do
    dir = trial!(root, tmp, dead_pid())
    assert listed?(root, dir)

    hand_back!(root)

    refute File.exists?(dir)
    refute listed?(root, dir)
  end

  @tag scenario: "testing/FR-1232/S2"
  test "a trial whose process lives stays when another hand-back starts", %{root: root, tmp: tmp} do
    live = trial!(root, tmp, System.pid())
    dead = trial!(root, tmp, dead_pid())

    hand_back!(root)

    assert File.dir?(live)
    assert listed?(root, live)
    refute File.exists?(dead)
  end

  @tag scenario: "testing/FR-1232/S3"
  test "an orphan shadow of 3 days goes when the gate worker starts", %{root: root, tmp: tmp} do
    old = Path.join(tmp, "gatehouse-shadow-111")
    fresh = Path.join(tmp, "gatehouse-shadow-222")
    other = Path.join(tmp, "someone-elses-dir")

    for d <- [old, fresh, other] do
      File.mkdir_p!(Path.join(d, "_build"))
      File.write!(Path.join(d, "mix.exs"), "")
    end

    for p <- [Path.join(old, "mix.exs"), Path.join(old, "_build"), old], do: age!(p, 3)
    age!(other, 9)

    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Gatehouse.ReapWorktrees.run([]) end) end)

    refute File.exists?(old)
    assert File.dir?(fresh)
    assert File.dir?(other)
  end

  test "a shadow whose checkout is gone goes at once, a live one stays", %{root: root, tmp: tmp} do
    live = Path.join(tmp, "gatehouse-shadow-333")
    git!(root, ["worktree", "add", "-q", "--detach", live, "HEAD"])
    gone = Path.join(tmp, "gatehouse-shadow-444")
    File.mkdir_p!(gone)

    File.write!(
      Path.join(gone, ".git"),
      "gitdir: #{tmp}/missing/.git/worktrees/gatehouse-shadow-444\n"
    )

    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Gatehouse.ReapWorktrees.run([]) end) end)

    refute File.exists?(gone)
    assert File.dir?(live)
    assert listed?(root, live)
  end

  test "the gate worker script reaps before its first step" do
    script =
      Path.expand(
        "../../../gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh",
        __DIR__
      )

    body = File.read!(script)
    assert body =~ "gatehouse.reap_worktrees"

    assert elem(:binary.match(body, "gatehouse.reap_worktrees"), 0) <
             elem(:binary.match(body, "checkout()"), 0)
  end
end
