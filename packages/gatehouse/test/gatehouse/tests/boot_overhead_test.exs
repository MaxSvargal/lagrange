defmodule Gatehouse.Tests.BootOverheadTest do
  # protects: testing/FR-1332: the start overhead of each item is recorded per directory,
  # printed in the step report, and read back as the floor under which items merge.
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{Settings, StartOverhead, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    %{store: Path.join(dir, "store/x-passes"), dir: dir}
  end

  defp log(dir, name, seconds) do
    path = Path.join(dir, "#{name}.log")

    File.write!(
      path,
      "...\nFinished in #{seconds} seconds (0.1s async, 0.2s sync)\n3 tests, 0 failures\n"
    )

    path
  end

  @tag scenario: "testing/FR-1332/S3"
  test "S3: the report prints each item's overhead and the items under 10 s", ctx do
    items = [
      %{name: "a", dir: "apps/a", wall_ms: 5_000, log: log(ctx.dir, "a", 3.0)},
      %{name: "b", dir: "apps/a", wall_ms: 42_000, log: log(ctx.dir, "b", 40.0)},
      %{name: "c", dir: "apps/c", wall_ms: 7_000, log: log(ctx.dir, "c", 5.0)}
    ]

    lines = StartOverhead.finish(ctx.store, items)

    assert lines == [
             "  a: start overhead 2.0 s",
             "  b: start overhead 2.0 s",
             "  c: start overhead 2.0 s",
             "  2 items under 10 s",
             "  start overhead by phase: unsplit 6.0 s"
           ]

    assert_received {:mix_shell, :info, ["  a: start overhead 2.0 s"]}
    assert Store.samples(ctx.store, :boot) == %{"apps/a" => [2000, 2000], "apps/c" => [2000]}
  end

  @tag scenario: "testing/FR-1332/S4"
  test "S4: a merge_floor setting replaces the measure", ctx do
    for ms <- [2000, 2000, 2000], do: Store.record_duration(ctx.store, "apps/a", :boot, ms)

    assert StartOverhead.floor_ms(ctx.store, "apps/a", Settings.build("/r", merge_floor: 45)) ==
             45_000

    assert StartOverhead.floor_ms(ctx.store, "apps/a", Settings.build("/r", [])) == 20_000
  end

  @tag scenario: "testing/FR-1332/S1"
  test "S1: the floor follows the measured start", ctx do
    for ms <- [9000, 3000, 2000, 2000, 1000],
        do: Store.record_duration(ctx.store, "apps/a", :boot, ms)

    settings = Settings.build("/r", [])

    assert StartOverhead.floor_ms(ctx.store, "apps/a", settings) == 20_000
    assert StartOverhead.floor_ms(ctx.store, "apps/none", settings) == 20_000
  end

  @tag scenario: "testing/FR-1332/S2"
  test "S2: the floor is held between 10 s and 60 s", ctx do
    Store.record_duration(ctx.store, "apps/fast", :boot, 400)
    Store.record_duration(ctx.store, "apps/slow", :boot, 25_000)
    settings = Settings.build("/r", [])

    assert StartOverhead.floor_ms(ctx.store, "apps/fast", settings) == 10_000
    assert StartOverhead.floor_ms(ctx.store, "apps/slow", settings) == 60_000
  end
end
