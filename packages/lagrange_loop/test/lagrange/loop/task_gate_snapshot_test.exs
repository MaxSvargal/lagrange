# protects: coding-loop/FR-2026 the snapshot a task gate runs in owns its deps, so precommit's deps_own step passes there
defmodule Lagrange.Loop.TaskGateSnapshotTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.TaskGate

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "testing/FR-9181/S6"
  test "submitting the same task twice delivers one verdict and still permits a retry" do
    owner = self()
    job = %{id: {"alpha", "1.1", "head"}, change: "alpha"}
    next = %{id: {"beta", "1.2", "head"}, change: "beta"}

    try do
      TaskGate.submit(job, fn ->
        send(owner, {:ready, self()})

        receive do
          :go -> :ok
        end
      end)

      assert_receive {:ready, worker}
      TaskGate.submit(job, fn -> send(owner, :duplicate) end)
      TaskGate.submit(next, fn -> :next end)
      send(worker, :go)
      assert_receive {:task_gate, ^next, :next}, 2_000
      refute_received :duplicate
      assert [{:verdict, ^job, :ok}] = TaskGate.arrived()
      TaskGate.submit(job, fn -> :retry end)
      assert_receive {:task_gate, ^job, :retry}, 2_000
    after
      TaskGate.stop()
    end
  end

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "wt")
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])
    write!(root, ".gitignore", "/deps/\n/_build/\n")
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    write!(root, "deps/dep_a/mix.exs", "a\n")
    {:ok, root: root, sha: String.trim(git!(root, ["rev-parse", "HEAD"]))}
  end

  @tag subject: "Lagrange.Loop.TaskGate.snapshot/2"
  test "the snapshot holds its own copy of the worktree's deps, not a link", %{
    root: root,
    sha: sha
  } do
    snap = TaskGate.snapshot(root, sha)

    assert {:ok, %{type: :directory}} = File.lstat(Path.join(snap, "deps"))
    assert File.read!(Path.join(snap, "deps/dep_a/mix.exs")) == "a\n"
    assert Gatehouse.DepsOwn.findings(snap) == []
  end

  @tag subject: "Lagrange.Loop.TaskGate.snapshot/2"
  test "a reused snapshot takes the worktree's deps again and drops a link left by an older loop",
       %{root: root, sha: sha} do
    snap = TaskGate.snapshot(root, sha)
    File.rm_rf!(Path.join(snap, "deps"))
    File.ln_s!(Path.join(root, "deps"), Path.join(snap, "deps"))
    write!(root, "deps/dep_b/mix.exs", "b\n")

    assert ^snap = TaskGate.snapshot(root, sha)
    assert {:ok, %{type: :directory}} = File.lstat(Path.join(snap, "deps"))
    assert File.read!(Path.join(snap, "deps/dep_b/mix.exs")) == "b\n"
  end

  @tag subject: "Lagrange.Loop.TaskGate.snapshot/2"
  test "a lock a killed git left in the snapshot does not crash the next gate",
       %{root: root, sha: sha} do
    snap = TaskGate.snapshot(root, sha)
    lock = git!(snap, ["rev-parse", "--path-format=absolute", "--git-path", "index.lock"])
    File.write!(String.trim(lock), "")

    assert ^snap = TaskGate.snapshot(root, sha)
    refute File.exists?(String.trim(lock))
  end

  defp write!(root, path, body) do
    file = Path.join(root, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end
end
