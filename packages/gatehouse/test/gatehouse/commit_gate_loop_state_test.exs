# protects: coding-loop/FR-791 - the orchestrator's tree that changes only loop state runs no product step; any other tree or actor runs the whole gate.
defmodule Gatehouse.CommitGateLoopStateTest do
  use ExUnit.Case, async: true

  import Gatehouse.Tests.CommitGateFixture
  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  defp stage_meta(%{project: project}, text) do
    put!(project, meta_path(), text)
    git!(project, ["add", meta_path()])
    String.trim(git!(project, ["write-tree"]))
  end

  test "a priority-only commit of the orchestrator records a green verdict and runs no step",
       %{tmp_dir: root} do
    fx = fixture(root, loop_state: true)
    tree = stage_meta(fx, meta(3))

    assert {out, 0} = commit(fx, "orchestrator")

    assert commits(fx) == "2\n"
    refute File.exists?(fx.marker), out
    assert out =~ "precommit: loop state only (priority of c); no product step runs"

    assert %{"status" => "ok", "reason" => "loop state only: priority of c"} =
             Verdicts.fetch(fx.project, tree, "precommit")
  end

  @tag subject: "coding-loop/FR-791/S2"
  test "another file in the tree runs the whole gate", %{tmp_dir: root} do
    fx = fixture(root, loop_state: true)
    stage_meta(fx, meta(3))
    stage(fx, source(:fixed))

    assert {out, 0} = commit(fx, "orchestrator")

    assert File.exists?(fx.marker), out
  end

  @tag subject: "coding-loop/FR-791/S3"
  test "another key of the metadata runs the whole gate", %{tmp_dir: root} do
    fx = fixture(root, loop_state: true)
    stage_meta(fx, meta(3, "draft"))

    assert {out, 0} = commit(fx, "orchestrator")

    assert File.exists?(fx.marker), out
  end

  @tag subject: "coding-loop/FR-791/S4"
  test "a priority-only commit of an agent runs the whole gate", %{tmp_dir: root} do
    fx = fixture(root, loop_state: true)
    git!(fx.project, ["switch", "-q", "--detach"])
    stage_meta(fx, meta(3))

    assert {out, 0} = commit(fx, "agent")

    assert File.exists?(fx.marker), out
  end

  @tag subject: "coding-loop/FR-791/S5"
  test "broken metadata is refused naming the file", %{tmp_dir: root} do
    fx = fixture(root, loop_state: true)
    tree = stage_meta(fx, meta(1) <> "priority: [3\n")

    assert {out, status} = commit(fx, "orchestrator")

    assert status != 0
    assert commits(fx) == "1\n"
    assert out =~ "#{meta_path()} does not parse", out
    refute File.exists?(fx.marker), out
    assert %{"status" => "failed"} = Verdicts.fetch(fx.project, tree, "precommit")
  end
end
