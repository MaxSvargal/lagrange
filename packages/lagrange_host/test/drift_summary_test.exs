defmodule LagrangeHost.DriftSummaryTest do
  @moduledoc "`deployment/FR-289/S1`: the drift summary names the tree it checked."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @script Path.join(LagrangeHost.package_roles(), "drift/files/product-drift-summarize")
  @ref "1f56d755b0000000000000000000000000000000"

  @tag scenario: "deployment/FR-289/S1"
  test "the summary holds the tree's commit and its Lagrange ref", %{tmp_dir: dir} do
    tree = Path.join(dir, "tree")
    File.mkdir_p!(tree)

    File.write!(
      Path.join(tree, "mix.lock"),
      ~s(%{\n  "lagrange": {:git, "git@example.com:o/lagrange.git", "#{@ref}", [ref: "#{@ref}"]},\n}\n)
    )

    git = fn args -> {_, 0} = System.cmd("git", ["-C", tree | args], stderr_to_stdout: true) end
    git.(["init", "-b", "main", "-q"])
    git.(["add", "mix.lock"])
    git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "t"])
    {head, 0} = System.cmd("git", ["-C", tree, "rev-parse", "HEAD"])

    result = Path.join(dir, "result.json")
    File.write!(result, ~s({"plays": []}))
    out = Path.join(dir, "drift.json")

    assert {_, 0} = System.cmd("python3", ["-I", @script, tree, "site.yml", out, result])

    summary = out |> File.read!() |> JSON.decode!()
    assert summary["tree"] == String.trim(head)
    assert summary["lagrange"] == @ref
  end
end
