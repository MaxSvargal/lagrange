# protects: coding-loop/FR-032 a landed main is pushed to main and green in one atomic leased push
defmodule Lagrange.Loop.RunnerLandPushTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Git, Land}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

    {:ok, origin: origin, root: root, wt: wt, dir: dir}
  end

  @tag scenario: "coding-loop/FR-032/S5"
  test "a landed M moves origin's main and green in one push", ctx do
    assert {:ok, m} = Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c", push: true)

    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert git!(ctx.origin, ["rev-parse", "green"]) == m
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == m
  end

  @tag scenario: "coding-loop/FR-032/S5"
  test "a push that moved origin's main after the fetch moves neither; the branch is graded again",
       ctx do
    test = self()
    other = Path.join(ctx.dir, "other")
    git!(ctx.dir, ["clone", "-q", ctx.origin, other])
    old = git!(ctx.origin, ["rev-parse", "main"])

    grade = fn wt ->
      send(test, {:graded, git!(wt, ["rev-parse", "HEAD~1"])})

      if git!(ctx.origin, ["rev-parse", "main"]) == old do
        File.write!(Path.join(other, "o.txt"), "o")
        git!(other, ["add", "-A"])
        git!(other, ["commit", "-q", "-m", "other landing"])
        git!(other, ["push", "-q", "origin", "main"])
      end

      %{passed: true, findings: []}
    end

    assert {:ok, m} =
             Land.land(ctx.root, ctx.wt, "loop/c/x", "main",
               subject: "c",
               grade: grade,
               push: true
             )

    x = git!(other, ["rev-parse", "HEAD"])
    assert_received {:graded, ^old}
    assert_received {:graded, ^x}
    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert git!(ctx.origin, ["rev-parse", "green"]) == m
    assert git!(ctx.origin, ["rev-parse", "main^1"]) == x
  end

  defp git!(dir, args), do: Lagrange.Loop.Case.git!(dir, args, Git.runner_env())
end
