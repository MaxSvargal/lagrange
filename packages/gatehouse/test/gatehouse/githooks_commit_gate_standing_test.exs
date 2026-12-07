# protects: testing/FR-1344 - a verdict that stands on the staged tree, green or red, runs no step.
defmodule Gatehouse.GithooksCommitGateStandingTest do
  use ExUnit.Case, async: true

  import Gatehouse.Tests.CommitGateFixture

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  @tag subject: "testing/FR-1344/S3"
  test "a verdict that stands on the staged tree runs no step", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))
    :ok = Verdicts.record(fx.project, %{tree: tree, gate: "precommit", status: "ok"})

    assert {out, 0} = commit(fx, "orchestrator")

    assert out =~ "precommit: passed on tree #{String.slice(tree, 0, 12)}"
    assert ran(fx) == []
    assert commits(fx) == "2\n"
  end

  @tag subject: "testing/FR-1344/S3"
  test "a red verdict that stands on the staged tree refuses the commit", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))

    :ok =
      Verdicts.record(fx.project, %{
        tree: tree,
        gate: "precommit",
        status: "failed",
        failed: [%{step: "judge", finding: "lib/bad.ex:2: returns :bad"}]
      })

    assert {out, status} = commit(fx, "orchestrator")

    assert status != 0
    assert out =~ "judge: lib/bad.ex:2"
    assert ran(fx) == []
    assert commits(fx) == "1\n"
  end
end
