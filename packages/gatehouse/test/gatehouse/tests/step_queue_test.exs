defmodule Gatehouse.Tests.StepQueueTest do
  @moduledoc """
  A step's work is one queue, by rank and then longest first, each item run
  under a test partition no running item of its directory holds
  (`testing/FR-1243`, design D3 and D4).
  """
  use ExUnit.Case, async: true
  # protects: a freed slot starts the next item, never one rank waiting on another

  alias Gatehouse.Tests.{Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"a", "a", [], []}, {"b", "b", [], []}, {"c", "c", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  @settings """
  [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "queue-test-passes"]]
  """

  # A git project under `tmp` whose store holds `durations` (ms by root-relative
  # path); the stub and its record stay beside it, out of the checkout.
  defp project!(tmp, durations) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, ".gatehouse.exs"), @settings)

    for {path, _ms} <- durations do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), "defmodule T do\nend\n")
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    store = Store.default(dir)
    for {path, ms} <- durations, do: Store.record_duration(store, path, :plain, ms)
    dir
  end

  defp selection(ranks) do
    %{tests: Map.keys(ranks), machine_global: MapSet.new(), ranks: ranks, run: nil}
  end

  defp files({_name, _dir, args, _env}), do: Enum.filter(args, &String.ends_with?(&1, ".exs"))

  # A lane runner in its own BEAM with three slots, its lanes read from a
  # file, on slot ports moved by GATEHOUSE_HEAVY_PORT. Its `mix` is a stub
  # that only times the lanes, so it compiles no lane directory first.
  @runner """
  Application.ensure_all_started(:mix)

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :partitioned
  end

  Process.register(
    Gatehouse.Tests.Lanes.slot_pool(units: 3, free: fn -> nil end),
    :gatehouse_lane_slots
  )

  [path] = System.argv()
  lanes = path |> File.read!() |> :erlang.binary_to_term()
  Gatehouse.Tests.Lanes.run(lanes, nil,
    root: File.cwd!(),
    table: Table,
    compile: false,
    compile_lanes: false
  )
  IO.puts("in")
  """

  # A `mix` that records its file, partition, start and end, and sleeps the
  # tenths of a second its file's name gives (`test/s0.6_test.exs`).
  @stub """
  #!/bin/sh
  for arg in "$@"; do
    case "$arg" in *_test.exs) file="$arg" ;; esac
  done
  secs=$(basename "$file" _test.exs | sed 's/^s//')
  now() { perl -MTime::HiRes=time -e 'printf "%d", time*1000'; }
  start=$(now)
  sleep "$secs"
  echo "$file ${MIX_TEST_PARTITION:-none} $start $(now)" >> "$RECORD"
  """

  defp run!(root, lanes) do
    dir = Path.dirname(root)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @stub)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    record = Path.join(dir, "record")
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"RECORD", record}]
    lanes = for {name, app, args, lane_env} <- lanes, do: {name, app, args, lane_env ++ env}
    path = Path.join(dir, "lanes.etf")
    File.write!(path, :erlang.term_to_binary(lanes))

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    slots = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.free_block(5))},
      {"GATEHOUSE_MACHINE_SLOTS", "3"},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_TEST_PASSES", nil},
      {"GATEHOUSE_KEEP_GOING", nil}
    ]

    {out, status} =
      System.cmd("elixir", code_path ++ ["-e", @runner, path],
        cd: root,
        env: slots,
        stderr_to_stdout: true
      )

    assert status == 0, out

    for line <- record |> File.read!() |> String.split("\n", trim: true) do
      [file, partition, start, stop] = String.split(line)
      {file, partition, String.to_integer(start), String.to_integer(stop)}
    end
    |> Enum.sort_by(&elem(&1, 2))
  end

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1243/S1"
  test "a later rank starts when a slot frees, not when the earlier rank ends", %{tmp_dir: dir} do
    ranks = %{
      "a/test/s0.6_test.exs" => 0,
      "a/test/s3.0_test.exs" => 1,
      "a/test/s2.0_test.exs" => 4
    }

    root =
      project!(dir, %{
        "a/test/s0.6_test.exs" => 60_000,
        "a/test/s3.0_test.exs" => 300_000,
        "a/test/s2.0_test.exs" => 200_000
      })

    lanes = Lanes.affected_lanes(Table, root, selection(ranks), cap: 3)

    assert Enum.map(lanes, &files/1) == [
             ["test/s0.6_test.exs"],
             ["test/s3.0_test.exs"],
             ["test/s2.0_test.exs"]
           ]

    # The pool admits in queue order; the three start within milliseconds,
    # too close for their recorded starts to keep it.
    records = run!(root, lanes)

    assert records |> Enum.map(&elem(&1, 0)) |> Enum.sort() ==
             ~w(test/s0.6_test.exs test/s2.0_test.exs test/s3.0_test.exs)

    starts = Enum.map(records, &elem(&1, 2))
    assert Enum.max(starts) - Enum.min(starts) < 1_000, "#{inspect(records)}"

    partitions = Enum.map(records, &elem(&1, 1))
    assert length(Enum.uniq(partitions)) == 3 and "none" not in partitions

    wall = Enum.max(Enum.map(records, &elem(&1, 3))) - Enum.min(starts)
    assert wall < 4_500, "the step took #{wall} ms; chained it takes 5600"
  end

  @tag scenario: "testing/FR-1243/S2"
  test "within a rank the longest goes first across packages", %{tmp_dir: dir} do
    durations = %{
      "a/test/x_test.exs" => 50_000,
      "b/test/y_test.exs" => 400_000,
      "c/test/z_test.exs" => 120_000
    }

    root = project!(dir, durations)
    ranks = Map.new(durations, fn {path, _} -> {path, :last} end)

    lanes = Lanes.affected_lanes(Table, root, selection(ranks), cap: 1)
    assert Enum.map(lanes, &elem(&1, 1)) == ~w(b c a)
  end

  @tag scenario: "testing/FR-1243/S3"
  test "a large directory is cut to the step's share", %{tmp_dir: dir} do
    big = for n <- 1..15, into: %{}, do: {"a/test/big#{n}_test.exs", 200_000}
    small = for n <- 1..6, into: %{}, do: {"b/test/small#{n}_test.exs", 100_000}
    durations = Map.merge(big, small)
    root = project!(dir, durations)
    ranks = Map.new(durations, fn {path, _} -> {path, :last} end)

    lanes = Lanes.affected_lanes(Table, root, selection(ranks), cap: 12)

    predicted =
      for {_name, app, _args, _env} = lane <- lanes do
        {app, lane |> files() |> Enum.map(&durations[Path.join(app, &1)]) |> Enum.sum()}
      end

    assert Enum.all?(predicted, fn {_app, ms} -> ms <= 300_000 end), inspect(predicted)
    assert predicted |> Enum.map(&elem(&1, 1)) |> Enum.sum() == 3_600_000

    assert Enum.map(predicted, &elem(&1, 1)) ==
             Enum.sort(Enum.map(predicted, &elem(&1, 1)), :desc)

    assert predicted |> Enum.map(&elem(&1, 0)) |> Enum.uniq() == ~w(b a)
  end

  @tag scenario: "testing/FR-1243/S4"
  test "the step reports its wall time against the bound" do
    step = %{total_ms: 2_400_000, mean_lanes: 6, longest_ms: 300_000, wall_ms: 900_000}

    assert {:warned, line, %{"wall_seconds" => 900, "wall_bound_seconds" => 500}} =
             Lanes.wall_bound(step, 1.25)

    assert line =~ "900 s actual against the 500 s bound"

    assert {:ok, _line, %{"wall_bound_seconds" => 500}} =
             Lanes.wall_bound(%{step | wall_ms: 480_000}, 1.25)
  end
end
