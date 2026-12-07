# protects: testing/FR-1024 - the commit gate's shadow worktree links the checkout's deps and deps_own accepts the link.
defmodule Gatehouse.GithooksCommitGateDepsOwnTest do
  use ExUnit.Case, async: true

  import Gatehouse.Tests.CommitGateFixture
  import Gatehouse.GitFixture, only: [put!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  @tag subject: "testing/FR-1024/S1"
  test "the shadow worktree links the checkout deps and passes deps_own", %{tmp_dir: root} do
    fx = fixture(root, deps_own: true)
    put!(fx.project, "deps/dep/marker", "dep")
    File.write!(Path.join(fx.project, ".git/info/exclude"), "/deps\n", [:append])
    stage(fx, source(:fixed))
    put!(fx.project, "lib/bad.ex", source(:bad))

    assert {out, 0} = commit(fx, "orchestrator")

    assert out =~ "deps_own: deps is this checkout", out
    assert commits(fx) == "2\n"
  end
end
