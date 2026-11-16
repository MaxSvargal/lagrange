defmodule Ops.LandPlanTest do
  @moduledoc """
  `coding-loop/FR-357`: before any merge the landing tests each lane against
  the mirror's main and each pair of lanes, and packs lanes that conflict or
  share a path with no merge driver into different batches.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-357

  alias Ops.Land.Plan

  @moduletag :tmp_dir

  @gates "docs/agents/gates.md"
  @ledger "docs/agents/measurements.md"

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "repo")
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git(dir, ["clone", "-q", origin, root])
    put(root, ".gitattributes", "#{@ledger} merge=union\n")
    put(root, @gates, Enum.map_join(1..20, "", &"gate line #{&1}\n"))
    put(root, @ledger, "| date | figure |\n")
    put(root, "config.ex", "config :a, 1\n")
    commit(root, "init")
    git(root, ["push", "-q", "origin", "main"])

    lane(root, "lane/a", fn -> edit(root, @gates, "gate line 2\n", "gate line two\n") end)
    lane(root, "lane/b", fn -> edit(root, @gates, "gate line 19\n", "gate line nineteen\n") end)
    lane(root, "lane/c", fn -> put(root, "c.txt", "c\n") end)

    lane(root, "lane/m1", fn -> put(root, @ledger, "| date | figure |\n| 11-13 | 1 |\n") end)
    lane(root, "lane/m2", fn -> put(root, @ledger, "| date | figure |\n| 11-13 | 2 |\n") end)

    lane(root, "lane/d", fn -> put(root, "config.ex", "config :a, :lane\n") end)

    {:ok, root: root, origin: origin, env: identity()}
  end

  @tag scenario: "coding-loop/FR-357/S1"
  test "two lanes on one prose file go to different batches and the plan moves no ref", ctx do
    refs = refs(ctx)

    assert {:ok, plan} = Plan.run(ctx.root, ["lane/a", "lane/b", "lane/c"], env: ctx.env)

    assert plan.batches == [["lane/a", "lane/c"], ["lane/b"]]
    assert plan.conflicts == []
    text = Plan.format(plan, ctx.root)
    assert text =~ "batch 1: lane/a lane/c\nbatch 2: lane/b"
    assert text =~ "shared: lane/a and lane/b edit #{@gates}"
    assert refs(ctx) == refs
  end

  @tag scenario: "coding-loop/FR-357/S2"
  test "lanes that share only a path with a merge driver share a batch", ctx do
    assert {:ok, plan} = Plan.run(ctx.root, ["lane/m1", "lane/m2"], env: ctx.env)

    assert plan.batches == [["lane/m1", "lane/m2"]]
    assert plan.conflicts == []
  end

  @tag scenario: "coding-loop/FR-357/S2"
  test "a pair conflict separates lanes that touch no common path otherwise", ctx do
    git(ctx.root, ["switch", "-q", "-c", "lane/m3", "main"])
    put(ctx.root, "config.ex", "config :a, :m3\n")
    commit(ctx.root, "m3")
    git(ctx.root, ["switch", "-q", "main"])

    assert {:ok, plan} = Plan.run(ctx.root, ["lane/d", "lane/m3", "lane/c"], env: ctx.env)

    assert plan.batches == [["lane/d", "lane/c"], ["lane/m3"]]
    assert [{"lane/d", "lane/m3", ["config.ex"]}] = plan.conflicts
    assert Plan.format(plan, ctx.root) =~ "conflict: lane/d with lane/m3 in config.ex"
  end

  @tag scenario: "coding-loop/FR-357/S3"
  test "a lane that conflicts with main is in no batch and gets the merge command", ctx do
    put(ctx.root, "config.ex", "config :a, :main\n")
    commit(ctx.root, "main moves")
    git(ctx.root, ["push", "-q", "origin", "main"])

    assert {:ok, plan} = Plan.run(ctx.root, ["lane/d", "lane/c"], env: ctx.env)

    assert plan.batches == [["lane/c"]]
    assert plan.refused == [{"lane/d", ["config.ex"]}]
    text = Plan.format(plan, ctx.root)
    assert text =~ "refused: lane/d conflicts with origin/main in config.ex"
    assert text =~ "merge --no-edit origin/main"
  end

  test "an unknown branch is refused before any plan", ctx do
    assert {:error, message} = Plan.run(ctx.root, ["lane/a", "lane/none"], env: ctx.env)
    assert message =~ "no such branch: lane/none"
  end

  defp refs(ctx) do
    for dir <- [ctx.root, ctx.origin],
        do: git(dir, ["for-each-ref", "--format=%(refname) %(objectname)", "refs/heads"])
  end

  defp lane(root, branch, fun) do
    git(root, ["switch", "-q", "-c", branch, "main"])
    fun.()
    commit(root, branch)
    git(root, ["switch", "-q", "main"])
  end

  defp edit(root, rel, from, to) do
    path = Path.join(root, rel)
    File.write!(path, String.replace(File.read!(path), from, to))
  end

  defp put(root, rel, text) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp commit(root, message) do
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], env: identity(), stderr_to_stdout: true)
    out
  end

  defp identity do
    [
      {"GIT_AUTHOR_NAME", "t"},
      {"GIT_AUTHOR_EMAIL", "t@example.com"},
      {"GIT_COMMITTER_NAME", "t"},
      {"GIT_COMMITTER_EMAIL", "t@example.com"},
      {"GIT_CONFIG_GLOBAL", "/dev/null"}
    ]
  end
end
