# protects: testing/FR-1344 - an unstaged edit stays out of the verdict, a person's red commit is refused and an unjudged run lets it through.
# protects: testing/FR-12280 - a step's command sees none of the variables git hands its hook, and the gate's commit keeps the author.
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

    assert {out, 0} = commit(fx, "orchestrator")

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

    assert {out, 0} = commit(fx, "orchestrator")

    assert [dir] = ran(fx)
    assert File.read!(Path.join(dir, "deps/dep/marker")) == "dep", out
  end

  @tag scenario: "verification/FR-9172/S6"
  test "the shadow worktree of a clone gets its linked deps by their real path", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "deps/dep/marker", "dep")
    File.write!(Path.join(fx.project, ".git/info/exclude"), "/deps\n", [:append])
    tree = String.trim(git!(fx.project, ["rev-parse", "HEAD^{tree}"]))

    {dir, env} =
      Gatehouse.Clone.with_checkout(fx.project, fn clone ->
        assert {:ok, _} = File.read_link(Path.join(clone, "deps"))
        Gatehouse.CommitGate.snapshot(clone, tree, Gatehouse.TempPath.unique())
      end)

    on_exit(fn -> File.rm_rf!(dir) end)
    {real, 0} = System.cmd("pwd", ["-P"], cd: Path.join(fx.project, "deps"))
    assert {"MIX_DEPS_PATH", String.trim(real)} in env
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
    assert {out, status} = commit(fx, "orchestrator")
    assert status != 0
    assert out =~ "the commit is refused"
    assert commits(fx) == "2\n"
  end

  for {route, id} <- [{"checkout", "S1"}, {"shadow worktree", "S2"}] do
    @tag scenario: ["testing/FR-12280/S1", "testing/FR-12280/S2"]
    test "a step in the #{route} sees none of the variables of the hook", %{tmp_dir: root} do
      fx = fixture(root)
      stage(fx, source(:fixed))
      shadow? = unquote(id) == "S2"
      if shadow?, do: put!(fx.project, "lib/bad.ex", source(:bad))

      assert {out, 0} = commit(fx, "orchestrator")

      assert [dir] = ran(fx)
      assert out =~ "shadow worktree" == shadow?, out
      assert step_git_env(fx) -- Map.keys(System.get_env()) == []

      author = git!(dir, ["log", "-1", "--format=%s by %an <%ae>"])
      assert not shadow? or author == "commit gate by t <t@t>\n"
    end
  end
end
