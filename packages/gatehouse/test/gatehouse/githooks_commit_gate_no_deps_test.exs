# protects: testing/FR-1344 - a commit gate that finds no deps is unjudged: a person's commit passes, an actor's is refused.
defmodule Gatehouse.GithooksCommitGateNoDepsTest do
  use ExUnit.Case, async: true

  import Gatehouse.Tests.CommitGateFixture

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  @tag subject: "testing/FR-1344/S6"
  test "a person's commit passes a checkout with no deps, an actor's is refused", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))
    stub = Path.join(fx.bin, "mix")

    File.write!(
      stub,
      "#!/bin/sh\n[ \"$1\" = gatehouse.run ] && " <>
        "{ echo \"** (Mix) Can't continue due to errors on dependencies\" >&2; exit 1; }\n" <>
        ~s(exec '#{System.find_executable("mix")}' "$@"\n)
    )

    assert {out, 0} = commit(fx, nil)

    assert commits(fx) == "2\n"
    assert out =~ "found no deps"
    assert Verdicts.fetch(fx.project, tree, "precommit") == nil

    stage(fx, source(:again))
    assert {out, status} = commit(fx, "orchestrator")
    assert status != 0
    assert out =~ "the commit is refused"
    assert commits(fx) == "2\n"
  end
end
