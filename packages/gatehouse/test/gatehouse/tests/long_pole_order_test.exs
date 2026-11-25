defmodule Gatehouse.Tests.LongPoleOrderTest do
  @moduledoc """
  The long poles of a step start first, after the items of rank 0
  (`testing/FR-1360`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1360: the item that bounds a step's wall time never starts late

  alias Gatehouse.Tests.{Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: for(dir <- dirs(), do: {dir, dir, [], []})

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2

    def dirs, do: for(n <- 1..20, do: "d#{n}")
  end

  # The queue of `items` (`{seconds, rank}`, each one file of a directory of
  # its own, `d1` on) on `cap` lanes, as the items in their start order.
  defp queue(tmp, items, cap, settings \\ "") do
    root = Path.join(tmp, "proj#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)

    File.write!(Path.join(root, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "pole-test-passes"#{settings}]]
    """)

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    store = Store.default(root)
    named = Enum.zip(Table.dirs(), items)

    for {dir, {seconds, _rank}} <- named do
      File.mkdir_p!(Path.join([root, dir, "test"]))
      File.write!(Path.join(root, "#{dir}/test/a_test.exs"), "defmodule T do\nend\n")
      Store.record_duration(store, "#{dir}/test/a_test.exs", :plain, seconds * 1000)
    end

    ranks = Map.new(named, fn {dir, {_seconds, rank}} -> {"#{dir}/test/a_test.exs", rank} end)
    selection = %{tests: Map.keys(ranks), machine_global: MapSet.new(), ranks: ranks, run: nil}
    lanes = Lanes.affected_lanes(Table, root, selection, cap: cap)
    for {_name, dir, _args, _env} <- lanes, do: Map.new(named)[dir]
  end

  defp start_line do
    receive do
      {:mix_shell, :info, ["  " <> line]} ->
        if line =~ "s of wall time on", do: line, else: start_line()

      {:mix_shell, _kind, _line} ->
        start_line()
    after
      0 -> nil
    end
  end

  @tag scenario: "testing/FR-1360/S1"
  test "a far long pole starts before near short items", %{tmp_dir: tmp} do
    assert queue(tmp, [{60, 1}, {90, 2}, {400, :last}], 2) == [{400, :last}, {60, 1}, {90, 2}]
  end

  @tag scenario: "testing/FR-1360/S2"
  test "a rank-0 item still starts first", %{tmp_dir: tmp} do
    assert queue(tmp, [{50, 1}, {400, :last}, {20, 0}], 2) == [{20, 0}, {400, :last}, {50, 1}]
  end

  @tag scenario: "testing/FR-1360/S3"
  test "items under the share keep the rank order", %{tmp_dir: tmp} do
    items = [{150, :last}, {100, 1}] ++ for(n <- 1..9, do: {145 + n, 3})

    assert Enum.sum_by(items, &elem(&1, 0)) == 1_600
    queue = queue(tmp, items, 4)

    assert Enum.find_index(queue, &(&1 == {100, 1})) <
             Enum.find_index(queue, &(&1 == {150, :last}))

    line = start_line()
    assert line =~ "1600 s predicted, about 400 s of wall time on 4 lanes"
    refute line =~ "long poles"
  end

  @tag scenario: "testing/FR-1360/S4"
  test "several long poles go longest first", %{tmp_dir: tmp} do
    items = [{70, 1}, {250, 2}, {380, :last}, {60, 3}, {40, 0}]
    assert Enum.sum_by(items, &elem(&1, 0)) == 800

    assert queue(tmp, items, 2) == [{40, 0}, {380, :last}, {250, 2}, {70, 1}, {60, 3}]
  end

  @tag scenario: "testing/FR-1360/S5"
  test "the setting turns it off and the start line names the poles", %{tmp_dir: tmp} do
    items = [{60, 1}, {90, 2}, {400, :last}]

    assert queue(tmp, items, 2, ", long_pole: 0") == items
    refute start_line() =~ "long poles"

    assert queue(tmp, items, 2) == [{400, :last}, {60, 1}, {90, 2}]
    assert start_line() =~ "long poles: d3 400 s"
  end

  @tag subject: "testing/FR-1360/S5"
  test "the start line names no pole that keeps its place", %{tmp_dir: tmp} do
    assert queue(tmp, [{400, 1}, {390, :last}, {60, 2}], 2) ==
             [{400, 1}, {390, :last}, {60, 2}]

    assert start_line() =~ ~r/on 2 lanes; long poles: d2 390 s$/
  end
end
