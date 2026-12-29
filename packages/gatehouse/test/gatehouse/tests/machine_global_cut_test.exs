defmodule Gatehouse.Tests.MachineGlobalCutTest do
  @moduledoc """
  The lane table says into how many machine-global items the serial lane's
  files of a rank are cut and how many of them run at once
  (`testing/FR-1508`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1508: machine-global work fills the servers the table holds and no more

  alias Gatehouse.Tests.{Lanes, Risk, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Plain do
    def base_lanes, do: [{"a", "a", [], []}, {"a-global", "a", [], []}]
    def split("a-global"), do: :serial
    def split(_name), do: :partitioned
    def cases, do: 2
    def partitions, do: 8
  end

  defmodule Two do
    defdelegate base_lanes, to: Plain
    defdelegate split(name), to: Plain
    defdelegate cases, to: Plain
    defdelegate partitions, to: Plain
    def machine_global_partitions, do: 2
  end

  defmodule Four do
    defdelegate base_lanes, to: Plain
    defdelegate split(name), to: Plain
    defdelegate cases, to: Plain
    defdelegate partitions, to: Plain
    def machine_global_partitions, do: 4
  end

  # A git project under `tmp` whose store holds `durations` (seconds by file
  # of directory `a`), and the step's items of its machine-global `files`.
  defp lanes(tmp, table, durations, ranks) do
    root = Path.join(tmp, "proj")
    File.mkdir_p!(Path.join(root, "a/test"))

    File.write!(Path.join(root, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "cut-test-passes"]]
    """)

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    store = Store.default(root)

    for {file, seconds} <- durations do
      File.write!(Path.join([root, "a/test", file]), "defmodule T do\nend\n")
      Store.record_duration(store, "a/test/#{file}", :machine_global, seconds * 1000)
    end

    tests = for {file, _seconds} <- durations, do: "a/test/#{file}"

    selection = %{
      tests: tests,
      machine_global: MapSet.new(tests),
      ranks: Map.new(ranks, fn {file, rank} -> {"a/test/#{file}", rank} end),
      run: nil
    }

    {root, Lanes.affected_lanes(table, root, selection, cap: 8)}
  end

  defp global(lanes), do: Enum.filter(lanes, &String.starts_with?(elem(&1, 0), "a-global"))

  defp files({_name, _dir, args, _env}),
    do: for(arg <- args, String.ends_with?(arg, ".exs"), do: Path.basename(arg))

  @rank [
    {"f1_test.exs", 700},
    {"f2_test.exs", 700},
    {"f3_test.exs", 700},
    {"f4_test.exs", 700},
    {"f5_test.exs", 100},
    {"f6_test.exs", 80}
  ]

  @tag scenario: "testing/FR-1508/S1"
  test "a table of four cuts a rank into four items", %{tmp_dir: tmp} do
    {_root, lanes} = lanes(tmp, Four, @rank, Map.new(@rank, fn {file, _} -> {file, 1} end))
    items = global(lanes)

    assert Enum.sort(Enum.map(items, &elem(&1, 0))) ==
             for(n <- 1..4, do: "a-global-#{n}of4")

    seconds = Map.new(@rank)
    assert Enum.all?(items, &(&1 |> files() |> Enum.sum_by(fn f -> seconds[f] end) <= 800))
    assert items |> Enum.flat_map(&files/1) |> Enum.sort() == Enum.map(@rank, &elem(&1, 0))
  end

  @tag scenario: "testing/FR-1508/S3"
  test "a table that exports nothing keeps two", %{tmp_dir: tmp} do
    {_root, lanes} = lanes(tmp, Plain, @rank, Map.new(@rank, fn {file, _} -> {file, 1} end))

    assert lanes |> global() |> Enum.map(&elem(&1, 0)) |> Enum.sort() ==
             ["a-global-1of2", "a-global-2of2"]
  end

  # A `mix` that records the start and end of its machine-global item or plain
  # file. A `long` item and a plain one end only once all six machine-global
  # items have started, so either would keep a step that holds one back.
  @stub """
  #!/bin/sh
  kind=plain
  case "$*" in *global_test.exs*) kind=global ;; esac
  echo "start $kind $MIX_TEST_PARTITION" >> "$RECORD"
  case "$*" in
    *long_global*|*plain_test*)
      tries=0
      while [ "$(grep -c 'start global' "$RECORD")" -lt 6 ]; do
        tries=$((tries + 1))
        [ "$tries" -gt 300 ] && exit 1
        sleep 0.1
      done
      ;;
    *) sleep 0.3 ;;
  esac
  echo "end $kind $MIX_TEST_PARTITION" >> "$RECORD"
  """

  @ranks [
    {"long_global_test.exs", 60, 0},
    {"b_global_test.exs", 50, 0},
    {"c_global_test.exs", 55, 1},
    {"d_global_test.exs", 45, 1},
    {"e_global_test.exs", 40, 2},
    {"f_global_test.exs", 58, 2}
  ]

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1508/S2"
  test "no more items run at once than the table holds", %{tmp_dir: tmp} do
    durations = for {file, seconds, _rank} <- @ranks, do: {file, seconds}
    ranks = for {file, _seconds, rank} <- @ranks, do: {file, rank}
    {root, lanes} = lanes(tmp, Two, durations, ranks)
    items = global(lanes)
    assert length(items) == 6

    assert Enum.flat_map(items, &files/1) ==
             durations |> Enum.sort_by(&(-elem(&1, 1))) |> Enum.map(&elem(&1, 0))

    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @stub)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    record = Path.join(tmp, "record")
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"RECORD", record}]

    plain = {"a", "a", ["test/plain_test.exs"], [{"MIX_TEST_PARTITION", Risk.pooled()}]}

    lanes =
      for {name, dir, args, lane_env} <- [plain | items], do: {name, dir, args, lane_env ++ env}

    Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Gatehouse.Config.put_scoped(:machine_slots_env, "4")
    pool = Lanes.slot_pool(units: 4, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)

    opts = [root: root, table: Two, slots: pool, compile: false, compile_lanes: false]
    assert :ok = Lanes.run(lanes, nil, opts ++ [alone_reruns: 1])

    events = record |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&String.split/1)

    running =
      Enum.scan([[] | events], fn
        ["start", "global", partition], running -> [partition | running]
        ["end", "global", partition], running -> List.delete(running, partition)
        _plain, running -> running
      end)

    assert running |> Enum.map(&length/1) |> Enum.max() == 2
    assert Enum.all?(running, &(Enum.uniq(&1) == &1 and &1 -- ["1", "2"] == []))
  end
end
