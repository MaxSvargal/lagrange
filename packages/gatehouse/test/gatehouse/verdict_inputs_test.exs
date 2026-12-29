defmodule Gatehouse.VerdictInputsTest do
  @moduledoc "A tree verdict stands only under the inputs it was recorded with (`gates/FR-1594`)."
  use ExUnit.Case, async: true

  # protects: gates/FR-1594: a green judged under another deps lock, settings or judging environment is not reused

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3, repo!: 2]

  alias Gatehouse.{Config, Verdicts}
  alias Gatehouse.Tests.CommitGateFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    var = "FR1594_" <> Integer.to_string(System.unique_integer([:positive]))
    on_exit(fn -> System.delete_env(var) end)

    repo = Path.join(tmp, "repo")
    File.mkdir_p!(repo)

    repo!(repo, %{
      ".gatehouse.exs" => "[base: \"main\", table: System.get_env(\"#{var}\") || \"gates.md\"]\n",
      "mix.lock" => "%{}\n",
      "a.txt" => "a\n"
    })

    tree = repo |> git!(["rev-parse", "HEAD^{tree}"]) |> String.trim()
    :ok = Verdicts.record(repo, %{tree: tree, gate: "precommit", status: "ok"})
    %{repo: repo, tree: tree, var: var}
  end

  @tag scenario: "gates/FR-1594/S1"
  test "S1: the same inputs reuse the verdict", ctx do
    assert %{"status" => "ok", "inputs" => <<_::binary-size(64)>>} =
             Verdicts.fetch(ctx.repo, ctx.tree, "precommit")
  end

  @tag scenario: "gates/FR-1594/S2"
  test "S2: another deps lock does not reuse it", ctx do
    put!(ctx.repo, "mix.lock", ~s(%{"dep": {:hex, :dep, "1.0.1"}}\n))
    assert Verdicts.fetch(ctx.repo, ctx.tree, "precommit") == nil
  end

  @tag scenario: "gates/FR-1594/S3"
  test "S3: other settings do not reuse it", ctx do
    System.put_env(ctx.var, "other.md")
    assert Verdicts.fetch(ctx.repo, ctx.tree, "precommit") == nil
  end

  @tag scenario: "gates/FR-1594/S4"
  test "S4: another judging environment does not reuse it", ctx do
    Config.with_scoped(:env, %{"GATEHOUSE_TIERS" => "off"}, fn ->
      assert Verdicts.fetch(ctx.repo, ctx.tree, "precommit") == nil
    end)

    assert %{"status" => "ok"} = Verdicts.fetch(ctx.repo, ctx.tree, "precommit")
  end

  @tag scenario: "gates/FR-1594/S5"
  test "S5: a row without inputs is read as before", ctx do
    row = %{tree: ctx.tree, gate: "precommit", status: "ok", failed: [], from: "host"}
    File.write!(Verdicts.path(ctx.repo), JSON.encode!(row) <> "\n", [:append])

    assert %{"from" => "host"} = Verdicts.fetch(ctx.repo, ctx.tree, "precommit")
  end

  @tag scenario: "gates/FR-1594/S6"
  @tag timeout: 900_000
  test "S6: the commit gate runs again under other settings", ctx do
    fx = CommitGateFixture.fixture(Path.join(ctx.tmp_dir, "gated"))

    put!(
      fx.project,
      ".gatehouse.exs",
      "[base: \"main\", table: System.get_env(\"#{ctx.var}\") || \"gates.md\", gates: FixtureGate]\n"
    )

    for name <- ["gates.md", "other.md"], do: put!(fx.project, name, "")
    git!(fx.project, ["add", ".gatehouse.exs", "gates.md", "other.md"])
    tree = CommitGateFixture.stage(fx, CommitGateFixture.source(:fixed))
    :ok = Verdicts.record(fx.project, %{tree: tree, gate: "precommit", status: "ok"})
    System.put_env(ctx.var, "other.md")

    assert {out, 0} = CommitGateFixture.commit(fx, "orchestrator")

    refute out =~ "precommit: passed on tree #{String.slice(tree, 0, 12)}"
    assert CommitGateFixture.ran(fx) != []
    assert CommitGateFixture.commits(fx) == "2\n"
  end
end
