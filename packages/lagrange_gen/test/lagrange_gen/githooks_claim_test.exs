defmodule LagrangeGen.GithooksClaimTest do
  # protects: coding-loop/FR-612 - a generated product names the claim
  # command, so its gate brief shows it and its commits claim their change.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @base Path.expand("../../priv/base/.gatehouse.exs", __DIR__)

  @tag scenario: "coding-loop/FR-612"
  test "the product template's githooks name the claim command", %{tmp_dir: root} do
    File.cp!(@base, Path.join(root, ".gatehouse.exs"))

    assert Gatehouse.Config.get(:githooks, [], root)[:claim] ==
             "mix lagrange.loop claim --auto"
  end
end
