defmodule Gatehouse.Tests.MachineGlobalCutTest do
  @moduledoc """
  The lane table says into how many machine-global items the serial lane's
  files of a rank are cut and how many of them run at once
  (`testing/FR-1508`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1508: machine-global work fills the servers the table holds and no more

  alias Gatehouse.Tests.{Lanes, Store}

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
end
