defmodule Gatehouse.Tests.ItemFloorTest do
  @moduledoc """
  The cut of a directory and rank gives a file predicted above the share an
  item of its own, makes no item that names no file, and no item below the
  floor of 4 files and 20 predicted seconds but the last (`testing/FR-1304`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1304: an item never names no file, so it never runs a whole
  # suite, and a directory is not split into items too small to pay their start

  alias Gatehouse.Tests.{Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @floor {4, 20_000}

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"ops", "ops", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  defp files(prefix, count), do: for(i <- 1..count, do: "test/#{prefix}#{i}_test.exs")

  defp weighted(groups),
    do: for({files, ms} <- groups, file <- files, into: %{}, do: {file, ms})

  # Each item but the last holds at least the floor's files or seconds.
  defp above_floor?(bins) do
    bins
    |> Enum.drop(-1)
    |> Enum.all?(fn {ms, files} -> length(files) >= 4 or ms >= 20_000 end)
  end

  @tag scenario: "testing/FR-1304/S1"
  test "the measured over-split", _context do
    long = files("long", 10)
    short = files("short", 90)
    free = files("free", 13)
    weighted = weighted([{long, 6_000}, {short, 1_000}, {free, 0}])
    all = long ++ short ++ free

    assert length(all) == 113
    assert weighted |> Map.values() |> Enum.sum() == 150_000

    bins = Lanes.cut(all, weighted, 30_000, @floor)

    assert length(bins) <= 8
    assert Enum.all?(bins, fn {_ms, files} -> files != [] end)
    assert above_floor?(bins), inspect(bins)
    assert bins |> Enum.flat_map(&elem(&1, 1)) |> Enum.sort() == Enum.sort(all)
  end

  @tag scenario: "testing/FR-1304/S2"
  test "one long file does not split its directory into single files", _context do
    rest = files("short", 30)
    weighted = weighted([{["test/slow_test.exs"], 400_000}, {rest, 3_000}])

    bins = Lanes.cut(["test/slow_test.exs" | rest], weighted, 60_000, @floor)

    assert length(bins) == 3, inspect(bins)
    assert {400_000, ["test/slow_test.exs"]} in bins
    others = List.delete(bins, {400_000, ["test/slow_test.exs"]})
    assert Enum.all?(others, fn {ms, _files} -> ms <= 60_000 end)
    assert others |> Enum.flat_map(&elem(&1, 1)) |> Enum.sort() == Enum.sort(rest)
  end

  @settings """
  [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "floor-test-passes"]]
  """

  defp project!(tmp, files) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, ".gatehouse.exs"), @settings)

    for path <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))

      File.write!(
        Path.join(dir, path),
        ~s(defmodule T do\n  use ExUnit.Case\n  test "t" do\n    :ok\n  end\nend\n)
      )
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    {dir, Store.default(dir)}
  end

  @tag scenario: "testing/FR-1304/S3"
  test "no item runs a whole suite", %{tmp_dir: tmp} do
    timed = ["ops/test/a_test.exs", "ops/test/b_test.exs"]
    free = for i <- 1..8, do: "ops/test/free#{i}_test.exs"
    {root, store} = project!(tmp, timed ++ free)

    for file <- timed, do: Store.record_duration(store, file, :plain, 1_000)
    for file <- free, do: Store.record_duration(store, file, :plain, 0)

    # 2 s predicted over 20 lanes: a share of 100 ms asks for 20 items of 10 files.
    selection = %{tests: timed ++ free, machine_global: MapSet.new(), ranks: %{}, run: nil}
    lanes = Lanes.affected_lanes(Table, root, selection, cap: 20)

    assert [{"ops", "ops", args, _env}] = lanes
    assert args |> Enum.filter(&String.ends_with?(&1, "_test.exs")) |> length() == 10

    for {name, _dir, args, _env} <- lanes,
        do: assert(Enum.any?(args, &String.ends_with?(&1, "_test.exs")), "#{name} names no file")
  end

  defmodule SerialTable do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"ops", "ops", [], []}, {"ops-serial", "ops", [], []}]

    @impl true
    def split("ops-serial"), do: :serial
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2

    @impl true
    def partitions, do: 2
  end

  @tag scenario: "testing/FR-1304/S3"
  test "a fixed partition left empty runs no suite", %{tmp_dir: tmp} do
    free = for i <- 1..3, do: "ops/test/global#{i}_test.exs"
    {root, store} = project!(tmp, free)
    for file <- free, do: Store.record_duration(store, file, :machine_global, 0)

    # Three files at 0 ms in the serial lane's two partitions: one holds them all.
    selection = %{tests: free, machine_global: MapSet.new(free), ranks: %{}, run: nil}
    lanes = Lanes.affected_lanes(SerialTable, root, selection, cap: 4)

    serial = for {"ops-serial" <> _ = name, _, _, _} <- lanes, do: name
    assert serial == ["ops-serial-1of2"]

    for {name, _dir, args, _env} <- lanes,
        do: assert(Enum.any?(args, &String.ends_with?(&1, "_test.exs")), "#{name} names no file")
  end
end
