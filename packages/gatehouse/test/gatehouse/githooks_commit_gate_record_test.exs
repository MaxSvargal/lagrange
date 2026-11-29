# protects: testing/FR-1344 - an actor's commit is the gate: the shipped pre-commit hook runs the precommit steps on the staged tree, records the verdict and refuses a red one.
Code.require_file("../support/commit_gate_fixture.exs", __DIR__)

defmodule Gatehouse.GithooksCommitGateRecordTest do
  use ExUnit.Case, async: true

  import Gatehouse.CommitGateFixture
  import Gatehouse.GitFixture, only: [git!: 2]

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  @tag subject: "testing/FR-1344/S1"
  test "a red step refuses the commit and records the red verdict", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:bad))

    assert {out, status} = commit(fx, "agent")

    assert status != 0
    assert commits(fx) == "1\n"
    assert out =~ "judge"
    assert out =~ "lib/bad.ex"
    assert out =~ "gatehouse-commit.log"

    assert %{"status" => "failed", "failed" => [%{"step" => "judge"}]} =
             Verdicts.fetch(fx.project, tree, "precommit")
  end

  @tag subject: "testing/FR-1344/S2"
  test "a green commit is made and records an ok verdict on its tree", %{tmp_dir: root} do
    fx = fixture(root)
    _red = stage(fx, source(:bad))
    assert {_, status} = commit(fx, "agent")
    assert status != 0

    stage(fx, source(:fixed))
    assert {out, 0} = commit(fx, "agent")

    assert commits(fx) == "2\n"
    assert length(ran(fx)) == 2
    head = String.trim(git!(fx.project, ["rev-parse", "HEAD^{tree}"]))
    assert %{"status" => "ok"} = Verdicts.fetch(fx.project, head, "precommit"), out
  end
end
