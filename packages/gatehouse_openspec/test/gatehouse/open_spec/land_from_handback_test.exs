defmodule Gatehouse.OpenSpec.LandFromHandbackTest do
  # protects: coding-loop/FR-955 - a lane's hand-back record carries what its landing needs
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.LaneReport
  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")

    server = Path.join(dir, "server.git")
    git(dir, ["init", "-q", "--bare", server])
    git(main, ["remote", "add", "server", server])

    old = lane(main, dir, "old")
    assert {:ok, _} = Land.enqueue(old, "lane/old", change: "c")

    x = lane(main, dir, "x")
    git(x, ["push", "-q", "server", "HEAD:refs/heads/lane/x"])
    assert {:ok, _} = LaneReport.tip(x, head(x), head(x), "server")

    {:ok, main: main, x: x}
  end

  defp lane(main, dir, name) do
    path = Path.join([dir, "wt", name])
    git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, path, "main"])
    put(path, name <> ".txt", name <> "\n")
    commit(path, "Add " <> name)
    path
  end

  defp head(dir) do
    {out, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: dir)
    String.trim(out)
  end

  defp note!(lane, kind, text), do: assert({:ok, _} = LaneReport.note(lane, kind, text))

  defp branches(main), do: main |> Land.queue() |> Enum.map(& &1["branch"])

  defp superseded(main) do
    main |> Store.dir() |> Store.outcomes(50) |> Enum.filter(&(&1["outcome"] == "superseded"))
  end

  @tag scenario: "coding-loop/FR-955/S1"
  test "a done lane queues from its record", ctx do
    note!(ctx.x, "status", "done")
    note!(ctx.x, "queue", ~s(--change c --rehearse "r1"))
    note!(ctx.x, "supersedes", "lane/old")
    record = LaneReport.path(ctx.x)

    assert {0, text} = Land.command(ctx.main, ["enqueue", "--from-handback", record], [])
    assert text =~ "queued lane/x"

    assert branches(ctx.main) == ["lane/x"]
    assert [%{"rehearse" => ["r1"], "change" => "c", "head" => head}] = Land.queue(ctx.main)
    assert head == head(ctx.x)

    assert [%{"branch" => "lane/old", "by" => "lane/x", "reason" => reason}] =
             superseded(ctx.main)

    assert reason =~ record
  end

  @tag scenario: "coding-loop/FR-955/S2"
  test "a failed lane is refused", ctx do
    note!(ctx.x, "status", "failed gate red on registries")
    note!(ctx.x, "queue", "--change c")
    record = LaneReport.path(ctx.x)

    assert {1, text} = Land.command(ctx.main, ["enqueue", "--from-handback", record], [])
    assert text =~ "gate red on registries"
    assert branches(ctx.main) == ["lane/old"]
  end

  @tag scenario: "coding-loop/FR-955/S3"
  test "an unpushed tip is refused", ctx do
    pushed = head(ctx.x)
    put(ctx.x, "more.txt", "more\n")
    commit(ctx.x, "Add more")
    claimed = head(ctx.x)
    assert {:ok, _} = LaneReport.tip(ctx.x, claimed, claimed, "server")
    note!(ctx.x, "status", "done")
    note!(ctx.x, "queue", "--change c")
    record = LaneReport.path(ctx.x)

    assert {1, text} = Land.command(ctx.main, ["enqueue", "--from-handback", record], [])
    assert text =~ claimed
    assert text =~ pushed
    assert branches(ctx.main) == ["lane/old"]
  end
end
