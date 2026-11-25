# protects: testing/FR-1344 - a partly staged commit is judged in a shadow worktree, and a person's commit runs no step.
Code.require_file("../support/commit_gate_fixture.exs", __DIR__)

defmodule Gatehouse.GithooksCommitGateShadowTest do
  use ExUnit.Case, async: true

  import Gatehouse.CommitGateFixture
  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  @tag subject: "testing/FR-1344/S4"
  test "an unstaged edit does not reach the verdict", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))
    put!(fx.project, "lib/bad.ex", source(:bad))

    assert {out, 0} = commit(fx, "agent")

    assert commits(fx) == "2\n"
    assert [dir] = ran(fx)
    refute Path.expand(dir) == Path.expand(fx.project)
    assert out =~ "shadow worktree"
    assert String.trim(git!(fx.project, ["rev-parse", "HEAD^{tree}"])) == tree
    assert %{"status" => "ok"} = Verdicts.fetch(fx.project, tree, "precommit")
    assert File.read!(Path.join(fx.project, "lib/bad.ex")) == source(:bad)
  end

  @tag subject: "testing/FR-1344/S5"
  test "a commit with no actor runs no step", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:bad))

    assert {_out, 0} = commit(fx, nil)

    assert commits(fx) == "2\n"
    assert ran(fx) == []
    assert Verdicts.fetch(fx.project, tree, "precommit") == nil
  end
end
