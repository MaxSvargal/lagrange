# protects: coding-loop/FR-2026 a task gate's snapshot keeps its deps' mtimes, so Mix does not recompile every dependency in it
defmodule Lagrange.Loop.TaskGateSnapshotMtimeTest do
  @moduledoc """
  A `cp` with no copy-on-write (ext4, GNU `cp`, whose `-c` copies a SELinux
  context and no timestamps) is the one on `PATH`: a shim that refuses
  `-c` and `--reflink`, so the copy takes the plain path on every host.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.TaskGate

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @old {{2020, 1, 1}, {0, 0, 0}}

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    shim = Path.join(bin, "cp")

    File.write!(shim, """
    #!/bin/sh
    for a in "$@"; do case "$a" in -c|--reflink*) exit 1;; esac; done
    exec #{System.find_executable("cp")} "$@"
    """)

    File.chmod!(shim, 0o755)
    with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH", "")})

    root = Path.join(dir, "wt")
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])
    File.write!(Path.join(root, ".gitignore"), "/deps/\n/_build/\n")
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])

    for rel <- ["deps/dep_a/mix.exs", "_build/dev/lib/dep_a/.mix/compile.elixir"] do
      file = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(file))
      File.write!(file, "a\n")
      File.touch!(file, @old)
    end

    {:ok, root: root, sha: String.trim(git!(root, ["rev-parse", "HEAD"]))}
  end

  @tag subject: "Lagrange.Loop.TaskGate.snapshot/2/mtimes"
  test "the snapshot's deps and _build keep the worktree's mtimes", %{root: root, sha: sha} do
    snap = TaskGate.snapshot(root, sha)

    for rel <- ["deps/dep_a/mix.exs", "_build/dev/lib/dep_a/.mix/compile.elixir"] do
      assert File.stat!(Path.join(snap, rel), time: :universal).mtime == @old, rel
    end
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end
end
