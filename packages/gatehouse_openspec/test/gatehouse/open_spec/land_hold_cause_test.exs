defmodule Gatehouse.OpenSpec.LandHoldCauseTest do
  # protects: coding-loop/FR-954 - a hold whose cause is a ref lifts when the cause lands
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

  defp lane(main, dir, name) do
    path = Path.join([dir, "wt", name])
    git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, path, "main"])
    put(path, name <> ".txt", name <> "\n")
    commit(path, "Add " <> name)
    path
  end

  defp passing, do: fn _step, _entry, _lane -> :ok end

  defp outcomes(main), do: main |> Store.dir() |> Store.outcomes(50)

  @tag scenario: "coding-loop/FR-954/S1"
  test "a hold on a branch lifts when it lands and keeps its place", ctx do
    b = lane(ctx.main, ctx.dir, "b")
    assert {:ok, first} = Land.enqueue(b, "lane/b", change: "b")
    assert {:ok, _} = Land.hold(ctx.main, "lane/b", {:branch, "lane/a"})
    a = lane(ctx.main, ctx.dir, "a")
    assert {:ok, _} = Land.enqueue(a, "lane/a", change: "a")
    c = lane(ctx.main, ctx.dir, "c")
    assert {:ok, _} = Land.enqueue(c, "lane/c", change: "c")

    assert {:ok, landed} = Land.run(ctx.main, steps: passing())
    assert Enum.map(landed, & &1["branch"]) == ["lane/a", "lane/b", "lane/c"]

    assert [%{"branch" => "lane/b", "landing" => "lane/a", "merge" => merge} = lift] =
             Enum.filter(outcomes(ctx.main), &(&1["outcome"] == "unheld"))

    assert merge == Enum.find(landed, &(&1["branch"] == "lane/a"))["merge"]
    assert lift["queued"] == first["queued"]
  end

  @tag scenario: "coding-loop/FR-954/S2"
  test "a text hold stays", ctx do
    a = lane(ctx.main, ctx.dir, "a")
    b = lane(ctx.main, ctx.dir, "b")
    assert {:ok, _} = Land.enqueue(b, "lane/b", change: "b")
    assert {:ok, _} = Land.hold(ctx.main, "lane/b", {:text, "owner decision pending"})
    assert {:ok, _} = Land.enqueue(a, "lane/a", change: "a")

    assert {:ok, [%{"branch" => "lane/a"}]} = Land.run(ctx.main, steps: passing())

    assert [%{"branch" => "lane/b", "held" => %{"text" => "owner decision pending"}}] =
             Land.queue(ctx.main)

    refute Enum.any?(outcomes(ctx.main), &(&1["outcome"] == "unheld"))

    assert :ok = Land.unhold(ctx.main, "lane/b")
    assert {:ok, [%{"branch" => "lane/b"}]} = Land.run(ctx.main, steps: passing())
  end
end
