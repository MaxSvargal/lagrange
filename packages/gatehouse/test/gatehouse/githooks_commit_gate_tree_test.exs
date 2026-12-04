# protects: testing/FR-1344 - an unstaged edit stays out of the verdict, a person's red commit is refused and an unjudged run lets it through.
defmodule Gatehouse.GithooksCommitGateTreeTest do
  use ExUnit.Case, async: true

  import Gatehouse.Tests.CommitGateFixture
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

  # A step that runs `mix` in a package with `MIX_DEPS_PATH` set to the
  # tree's own `deps/` (`boundary.packages`, `gettext`) found none in the
  # shadow, so a partly staged commit there was red on "the dependency is
  # not available".
  @tag subject: "testing/FR-1344/S4"
  test "the shadow worktree holds the deps of the checkout", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "deps/dep/marker", "dep")
    File.write!(Path.join(fx.project, ".git/info/exclude"), "/deps\n", [:append])
    stage(fx, source(:fixed))
    put!(fx.project, "lib/bad.ex", source(:bad))

    assert {out, 0} = commit(fx, "agent")

    assert [dir] = ran(fx)
    assert File.read!(Path.join(dir, "deps/dep/marker")) == "dep", out
  end

  @tag subject: "testing/FR-1344/S5"
  test "a commit with no actor runs the steps and a red one is refused", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:bad))

    assert {out, status} = commit(fx, nil)

    assert status != 0
    assert out =~ "judge" and out =~ "lib/bad.ex", out
    assert commits(fx) == "1\n"
    assert ran(fx) != []
    assert %{"status" => "failed"} = Verdicts.fetch(fx.project, tree, "precommit")
  end

  @tag subject: "testing/FR-1344/S6"
  test "a person's commit passes a run that ends environment", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))
    stub = Path.join(fx.bin, "mix")

    File.write!(
      stub,
      "#!/bin/sh\n[ \"$1\" = gatehouse.run ] && { echo 'no database' >&2; exit 75; }\n" <>
        ~s(exec '#{System.find_executable("mix")}' "$@"\n)
    )

    assert {out, 0} = commit(fx, nil)

    assert commits(fx) == "2\n"
    assert out =~ "environment"
    assert out =~ "gatehouse-commit.log"
    assert Verdicts.fetch(fx.project, tree, "precommit") == nil

    stage(fx, source(:again))
    assert {out, status} = commit(fx, "agent")
    assert status != 0
    assert out =~ "the commit is refused"
    assert commits(fx) == "2\n"
  end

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
    assert {out, status} = commit(fx, "agent")
    assert status != 0
    assert out =~ "the commit is refused"
    assert commits(fx) == "2\n"
  end
end
