# protects: coding-loop/FR-10147 no new turn starts while MemAvailable is under the floor, or swap is over its
# bound with MemAvailable under twice the floor
# protects: coding-loop/FR-10184 the run slice's measured headroom bounds the turns at once
defmodule Lagrange.Loop.MemoryHoldTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Limits

  @moduletag :tmp_dir

  defp meminfo(dir, available_mb, swap_total_mb, swap_free_mb) do
    path = Path.join(dir, "meminfo-#{available_mb}-#{swap_total_mb}-#{swap_free_mb}")

    File.write!(path, """
    MemTotal:       65536000 kB
    MemAvailable:   #{available_mb * 1024} kB
    SwapTotal:      #{swap_total_mb * 1024} kB
    SwapFree:       #{swap_free_mb * 1024} kB
    """)

    path
  end

  # {MemAvailable MB, SwapTotal MB, SwapFree MB, held?}
  @table [
    {30_000, 8192, 0, false},
    {12_000, 8192, 0, true},
    {12_000, 8192, 4097, false},
    {12_000, 8192, 4096, false},
    {16_384, 8192, 0, false},
    {8191, 8192, 8192, true},
    {8192, 8192, 8192, false},
    {9000, 0, 0, false}
  ]

  @tag scenario: "coding-loop/FR-10147/S1"
  test "the hold follows the floor and the swap bound", %{tmp_dir: dir} do
    for {available, total, free, held?} <- @table do
      opts = [meminfo: meminfo(dir, available, total, free)]
      assert Limits.memory_hold(opts) != nil == held?, inspect({available, total, free})

      assert Limits.under_memory(6, 2, opts) == if(held?, do: 2, else: 6),
             inspect({available, total, free})
    end
  end

  @tag scenario: "coding-loop/FR-10147/S2"
  test "an unreadable meminfo holds nothing", %{tmp_dir: dir} do
    assert Limits.memory_hold(meminfo: Path.join(dir, "none")) == nil
    assert Limits.under_memory(6, 2, meminfo: Path.join(dir, "none")) == 6
  end

  test "the hold names its reason", %{tmp_dir: dir} do
    assert Limits.memory_hold(meminfo: meminfo(dir, 12_000, 8192, 0)) ==
             "swap 100% in use, over the bound 50%, with MemAvailable 12000 MB under 16384 MB"

    assert Limits.memory_hold(meminfo: meminfo(dir, 4000, 0, 0)) ==
             "MemAvailable 4000 MB under the floor 8192 MB"
  end

  @gib 1024 * 1024 * 1024

  # {MemoryMax, MemoryCurrent, running, cost, slots}: 47 GiB with 7 units at 6 GiB each leaves room for none more.
  @slice [
    {47 * @gib, 42 * @gib, 7, 2 * @gib, 7},
    {47 * @gib, 21 * @gib, 7, 2 * @gib, 15},
    {47 * @gib, 7 * @gib, 7, 4 * @gib, 17}
  ]

  @tag scenario: "coding-loop/FR-10184/S1"
  test "the run slice's headroom over a unit's measured use bounds the slots", %{tmp_dir: dir} do
    for {bound, used, flight, cost, slots} <- @slice do
      bin = Path.join(dir, "bin-#{used}")
      File.mkdir_p!(bin)
      path = Path.join(bin, "systemctl")

      File.write!(path, """
      #!/bin/sh
      case "$*" in
        *MemoryMax*) echo #{bound} ;;
        *MemoryCurrent*) echo #{used} ;;
      esac
      """)

      File.chmod!(path, 0o755)
      assert {used, Limits.slice_slots(bin, flight, cost)} == {used, slots}
    end

    assert Limits.slice_slots(Path.join(dir, "bin-#{42 * @gib}"), 0, nil) == nil
  end
end
