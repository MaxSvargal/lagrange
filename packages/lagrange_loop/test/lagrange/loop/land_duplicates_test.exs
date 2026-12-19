# protects: coding-loop/FR-10454 a landing drops each branch commit whose patch the base already has, so main holds one copy
defmodule Lagrange.Loop.LandDuplicatesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Land.Steps
  alias Lagrange.Loop.{Git, Land}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "root")
    git!(dir, ["init", "-q", "-b", "main", root])
    File.write!(Path.join(root, "a.txt"), "a")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Start"])
    git!(root, ["switch", "-q", "--detach"])

    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])
    loop = commit(wt, "c.txt", "c: task 1.1")
    commit(wt, "d.txt", "c: task 1.2")

    copy = Path.join(dir, "copy")
    git!(root, ["worktree", "add", "-q", copy, "main"])
    git!(copy, ["cherry-pick", "-x", loop])
    git!(copy, ["switch", "-q", "--detach"])
    git!(wt, ["merge", "-q", "--no-edit", "main"])
    {:ok, root: root, wt: wt, loop: loop}
  end

  defp commit(wt, file, message) do
    File.write!(Path.join(wt, file), file)
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", message])
    git!(wt, ["rev-parse", "HEAD"])
  end

  defp subjects(dir, range),
    do:
      dir |> git!(["log", "--no-merges", "--format=%s", range]) |> String.split("\n", trim: true)

  @tag scenario: "coding-loop/FR-10454/S1"
  test "a branch that merged main and holds a commit main has a copy of lands one copy", ctx do
    old = git!(ctx.root, ["rev-parse", "main"])
    assert Enum.sort(subjects(ctx.wt, "main..HEAD")) == ["c: task 1.1", "c: task 1.2"]

    assert {:ok, m} = Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c")
    assert subjects(ctx.root, old <> ".." <> m) == ["c: task 1.2"]
    assert git!(ctx.root, ["show", m <> ":c.txt"]) == "c.txt"
    assert {:error, _} = Git.run(ctx.root, ["merge-base", "--is-ancestor", ctx.loop, m])
  end

  @tag scenario: "coding-loop/FR-10454/S2"
  test "the queue's rebase step drops the copy too, and leaves a clean branch alone", ctx do
    old = git!(ctx.root, ["rev-parse", "main"])
    refute Steps.rebased?(ctx.wt, old)

    assert Steps.rebase(ctx.wt, old) == :ok
    assert subjects(ctx.wt, old <> "..HEAD") == ["c: task 1.2"]
    assert Steps.rebased?(ctx.wt, old)

    head = git!(ctx.wt, ["rev-parse", "HEAD"])
    assert Steps.rebase(ctx.wt, old) == :ok
    assert git!(ctx.wt, ["rev-parse", "HEAD"]) == head
  end

  defp git!(dir, args) do
    case Git.run(dir, args) do
      {:ok, out} -> out
      {:error, error} -> flunk("git #{Enum.join(args, " ")}: #{inspect(error)}")
    end
  end
end
