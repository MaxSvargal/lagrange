defmodule Ops.CanaryCacheTest do
  @moduledoc "The `canary` step's recorded outcome is reused only for the range it measured (`testing/FR-1063`)."
  use ExUnit.Case, async: true

  # protects: testing/FR-1063

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(dir, args) do
    identity = ["-c", "user.name=t", "-c", "user.email=t@t"]
    {out, 0} = System.cmd("git", identity ++ args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp commit!(dir, file) do
    File.write!(Path.join(dir, file), file)
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "--quiet", "-m", file])
    git!(dir, ["rev-parse", "HEAD"])
  end

  # A Lagrange checkout three commits on, whose bare `origin`'s `main` is the
  # first, and one product it builds blocking.
  defp fixture(tmp) do
    product = Path.join(tmp, "product")
    lagrange = Path.join(tmp, "lagrange")
    origin = Path.join(tmp, "origin.git")

    for dir <- [product, lagrange],
        do: git!(tmp, ["init", "--quiet", "--initial-branch=main", dir])

    product_head = commit!(product, "mix.exs")

    canary = inspect(%{fixture: [git: product, ref: "main", blocking: true]})
    File.mkdir_p!(Path.join(lagrange, "ops"))
    File.write!(Path.join(lagrange, "ops/canary.exs"), canary)
    File.write!(Path.join(lagrange, ".gitignore"), "/tmp/\n")
    b1 = commit!(lagrange, "one")
    b2 = commit!(lagrange, "two")
    head = commit!(lagrange, "three")

    git!(tmp, ["init", "-b", "main", "--quiet", "--bare", origin])
    git!(lagrange, ["remote", "add", "origin", origin])
    git!(lagrange, ["push", "--quiet", "origin", "#{b1}:refs/heads/main"])
    git!(lagrange, ["fetch", "--quiet", "origin"])

    %{lagrange: lagrange, b1: b1, b2: b2, head: head, product_head: product_head}
  end

  @tag scenario: "testing/FR-1063/S1"
  test "a stamp recorded for one base does not match once origin/main moves the base",
       %{tmp_dir: tmp} do
    f = fixture(tmp)
    recorded = Ops.Canary.stamp(f.lagrange)
    assert recorded == "#{f.b1}..#{f.head};fixture=#{f.product_head}"

    git!(f.lagrange, ["push", "--quiet", "origin", "#{f.b2}:refs/heads/main"])
    git!(f.lagrange, ["fetch", "--quiet", "origin"])

    assert git!(f.lagrange, ["rev-parse", "HEAD"]) == f.head
    assert Ops.Canary.stamp(f.lagrange) == "#{f.b2}..#{f.head};fixture=#{f.product_head}"
    refute Ops.Canary.stamp(f.lagrange) == recorded
  end

  @tag scenario: "testing/FR-1063/S2"
  test "with base, head and product heads unchanged the stamp matches and no product is fetched",
       %{tmp_dir: tmp} do
    f = fixture(tmp)
    recorded = Ops.Canary.stamp(f.lagrange)

    assert Ops.Canary.stamp(f.lagrange) == recorded
    refute File.exists?(Path.join(f.lagrange, "tmp/canary"))
  end

  @tag subject: "testing/FR-1063/no-base"
  test "a checkout with no upstream and no origin/main has no stamp", %{tmp_dir: tmp} do
    f = fixture(tmp)
    git!(f.lagrange, ["remote", "remove", "origin"])

    assert Ops.Canary.stamp(f.lagrange) == nil
  end
end
