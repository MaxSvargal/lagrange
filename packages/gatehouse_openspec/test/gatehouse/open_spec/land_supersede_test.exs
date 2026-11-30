defmodule Gatehouse.OpenSpec.LandSupersedeTest do
  # protects: coding-loop/FR-953 - queueing supersedes the entries a branch already carries
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")
    {:ok, dir: dir, main: main}
  end

  defp lane(main, dir, name, from \\ "main") do
    path = Path.join([dir, "wt", name])
    git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, path, from])
    put(path, name <> ".txt", name <> "\n")
    commit(path, "Add " <> name)
    path
  end

  defp branches(main), do: main |> Land.queue() |> Enum.map(& &1["branch"])

  defp superseded(main) do
    main |> Store.dir() |> Store.outcomes(50) |> Enum.filter(&(&1["outcome"] == "superseded"))
  end

  @tag scenario: "coding-loop/FR-953/S1"
  test "a newer lane head supersedes its ancestor", ctx do
    a = lane(ctx.main, ctx.dir, "a")
    assert {:ok, _} = Land.enqueue(a, "lane/a", change: "x")
    a2 = lane(ctx.main, ctx.dir, "a2", "lane/a")
    assert {:ok, _} = Land.enqueue(a2, "lane/a2", change: "x")

    assert branches(ctx.main) == ["lane/a2"]

    assert [%{"branch" => "lane/a", "reason" => "descendant", "by" => "lane/a2"}] =
             superseded(ctx.main)
  end

  @tag scenario: "coding-loop/FR-953/S2"
  test "a merged entry never forms a train", ctx do
    a = lane(ctx.main, ctx.dir, "a")
    assert {:ok, _} = Land.enqueue(a, "lane/a", change: "x")
    git(ctx.main, ["merge", "-q", "--ff-only", "lane/a"])

    {:ok, log} = Agent.start_link(fn -> [] end)

    runner = fn step, entry, _lane ->
      Agent.update(log, &[{step, entry["branch"]} | &1])
      :ok
    end

    assert {:ok, []} = Land.run(ctx.main, steps: runner)
    assert Agent.get(log, & &1) == []
    assert Land.queue(ctx.main) == []
    assert [%{"branch" => "lane/a", "reason" => "merged"}] = superseded(ctx.main)
  end

  @tag scenario: "coding-loop/FR-953/S3"
  test "a sibling is kept", ctx do
    a = lane(ctx.main, ctx.dir, "a")
    b = lane(ctx.main, ctx.dir, "b")
    assert {:ok, _} = Land.enqueue(a, "lane/a", change: "x")
    assert {:ok, _} = Land.enqueue(b, "lane/b", change: "x")
    c = lane(ctx.main, ctx.dir, "c", "lane/a")
    assert {:ok, _} = Land.enqueue(c, "lane/c", change: "x")

    assert branches(ctx.main) == ["lane/b", "lane/c"]
    assert [%{"branch" => "lane/a"}] = superseded(ctx.main)
  end
end
