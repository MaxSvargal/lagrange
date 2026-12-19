defmodule Gatehouse.OpenSpec.LandOverdueTest do
  # protects: coding-loop/FR-650 - the land queue is overdue once its oldest
  # entry waited land: [cadence_hours:], and status names it and its holder
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @now "2026-12-14T12:00:00Z"

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")
    {:ok, now, 0} = DateTime.from_iso8601(@now)
    Gatehouse.Config.put_scoped(:land_now, fn -> now end)
    {:ok, main: main, now: now}
  end

  defp cadence(main, config),
    do: File.write!(Path.join(main, ".gatehouse.exs"), inspect(land: config))

  # An entry queued `hours` before the fixed clock.
  defp queue(ctx, branch, hours) do
    at = ctx.now |> DateTime.add(-hours * 3600) |> DateTime.to_iso8601()

    Store.put(Store.dir(ctx.main), %{
      "branch" => branch,
      "head" => String.duplicate("a", 40),
      "lane" => ctx.main,
      "queued" => at
    })
  end

  defp status(ctx) do
    assert {0, text} = Land.command(ctx.main, ["status"], [])
    text
  end

  @tag scenario: "coding-loop/FR-650/S2"
  test "a fresh queue is not overdue", ctx do
    cadence(ctx.main, cadence_hours: 6)
    queue(ctx, "lane/a", 1)
    queue(ctx, "lane/b", 5)
    refute status(ctx) =~ "overdue:"
  end

  @tag scenario: "coding-loop/FR-650/S1"
  test "the oldest entry decides, and no cadence_hours is never overdue", ctx do
    cadence(ctx.main, cadence_hours: 6)
    queue(ctx, "lane/new", 1)
    queue(ctx, "lane/old", 7)

    assert status(ctx) =~ ~r/^overdue: lane\/old waited 7h, nothing holds it$/m

    assert %{entry: %{"branch" => "lane/old"}, wait_h: 7, holder: :nothing} =
             Land.overdue(ctx.main, 6, ctx.now)

    cadence(ctx.main, max_lanes: 3)
    refute status(ctx) =~ "overdue:"
    assert Land.overdue(ctx.main, nil, ctx.now) == nil
  end

  @tag scenario: "coding-loop/FR-650/S1"
  test "a live owner of the oldest entry holds it", ctx do
    queue(ctx, "lane/old", 8)
    [entry] = Store.entries(Store.dir(ctx.main))
    me = %{"pid" => System.pid(), "started" => Land.Lock.started(System.pid())}
    Store.replace(Store.dir(ctx.main), Map.put(entry, "owner", me))

    assert %{holder: {:owner, pid}} = Land.overdue(ctx.main, 6, ctx.now)
    assert pid == me["pid"]
  end
end
