# protects: testing/FR-1839 - a checkout whose packages are not installed refuses the commit before any step and records no verdict; after the install the same tree is judged.
defmodule Gatehouse.CommitGatePackagesTest do
  use ExUnit.Case, async: true

  import Gatehouse.Tests.CommitGateFixture
  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  setup %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, ".gitignore", "node_modules/\n")
    put!(fx.project, "assets/package.json", "{}\n")
    # On a branch the hook of an agent runs the lane guards alone.
    git!(fx.project, ["switch", "-q", "--detach"])
    git!(fx.project, ["add", ".gitignore", "assets/package.json"])
    %{fx: fx, tree: stage(fx, source(:fixed))}
  end

  defp rows(fx, tree), do: Enum.filter(Verdicts.all(fx.project), &(&1["tree"] == tree))

  @tag scenario: "testing/FR-1839/S1"
  test "a missing install refuses at once and records nothing", %{fx: fx, tree: tree} do
    assert {out, status} = commit(fx, "agent")

    assert status != 0
    assert out =~ "assets in "
    assert out =~ "npm ci --prefix assets"
    assert rows(fx, tree) == []
    assert ran(fx) == [], out
    assert commits(fx) == "1\n"
  end

  @tag scenario: "testing/FR-1839/S2"
  test "after the install the tree is judged", %{fx: fx, tree: tree} do
    assert {_out, status} = commit(fx, "agent")
    assert status != 0

    File.mkdir_p!(Path.join(fx.project, "assets/node_modules"))
    assert {out, 0} = commit(fx, "agent")

    assert [_ | _] = ran(fx), out
    assert commits(fx) == "2\n"
    assert [%{"status" => "ok", "gate" => "precommit"} | _] = rows(fx, tree)
  end
end
