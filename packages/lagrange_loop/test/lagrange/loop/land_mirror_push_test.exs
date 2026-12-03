# protects: coding-loop/FR-685 a loop landing pushes only to the mirror on its host
defmodule Lagrange.Loop.LandMirrorPushTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Git, Land}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @remote "ssh://git@example.invalid/x.git"

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "root")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(dir, ["clone", "-q", origin, root])
    File.write!(Path.join(root, "a.txt"), "a")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "old"])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["switch", "-q", "--detach"])

    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])
    File.write!(Path.join(wt, "c.txt"), "c")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "c: task 1.1"])

    {:ok, origin: origin, root: root, wt: wt}
  end

  @tag scenario: "coding-loop/FR-685/S1"
  test "a bare mirror at a local path takes the landing's push", ctx do
    assert Land.mirror(ctx.root) == :ok
    git!(ctx.root, ["remote", "set-url", "--push", "origin", "file://" <> ctx.origin])
    assert Land.mirror(ctx.root) == :ok

    assert {:ok, m} = Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c", push: true)
    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert git!(ctx.origin, ["rev-parse", "green"]) == m
  end

  @tag scenario: "coding-loop/FR-685/S2"
  test "an origin whose push URL is not on this machine is refused before any push", ctx do
    git!(ctx.root, ["remote", "set-url", "--push", "origin", @remote])
    origin_main = git!(ctx.origin, ["rev-parse", "main"])
    base = git!(ctx.root, ["rev-parse", "refs/heads/main"])

    assert {:error, :push, detail} =
             Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c", push: true)

    assert detail =~ @remote
    assert git!(ctx.origin, ["rev-parse", "main"]) == origin_main
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == base
    assert git!(ctx.wt, ["symbolic-ref", "--short", "HEAD"]) == "loop/c/x"
  end

  test "a landing without push never asks where origin points", ctx do
    git!(ctx.root, ["remote", "set-url", "--push", "origin", @remote])
    assert {:ok, m} = Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c")
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == m
  end

  test "a base only on origin lands on a local branch made at its head", ctx do
    git!(ctx.root, ["push", "-q", "origin", "main:refs/heads/orch/b"])
    git!(ctx.root, ["fetch", "-q", "origin"])
    head = git!(ctx.root, ["rev-parse", "refs/remotes/origin/orch/b"])

    assert Land.branch_of(ctx.root, "origin/orch/b") == "orch/b"
    assert git!(ctx.root, ["rev-parse", "refs/heads/orch/b"]) == head
    assert {:ok, m} = Land.land(ctx.root, ctx.wt, "loop/c/x", "orch/b", subject: "c")
    assert git!(ctx.root, ["rev-parse", "refs/heads/orch/b"]) == m
  end

  defp git!(dir, args), do: Lagrange.Loop.Case.git!(dir, args, Git.runner_env())
end
