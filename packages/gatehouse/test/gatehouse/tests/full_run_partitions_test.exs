defmodule Gatehouse.Tests.FullRunPartitionsTest do
  @moduledoc """
  A full run splits a partitioned lane by a declared count, the table's
  `partitions/0`, `GATEHOUSE_TEST_PARTITIONS` or `tests: [partitions:]`,
  else `:auto` from the seat's CPUs over the host's heavy seats, and never
  by the lanes at once its start reading planned (`testing/FR-1418`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1418 - a busy start no longer leaves a product's full suite on one VM

  alias Gatehouse.Config
  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Unpinned do
    def base_lanes, do: [{"test", "", [], []}]
    def split(_name), do: :partitioned
  end

  defmodule PinnedTwo do
    def base_lanes, do: [{"test", "", [], []}]
    def split(_name), do: :partitioned
    def partitions, do: 2
  end

  # The start reading of a busy host: one lane at once, two cases.
  setup %{tmp_dir: tmp} do
    for table <- [Unpinned, PinnedTwo] do
      :persistent_term.put({Lanes, :budget, table}, %{
        units: 1,
        cases: 2,
        idle: 1,
        db_cases: nil,
        reason: "lanes 1 (cpu-bound)"
      })
    end

    Config.put_scoped(:root, tmp)
    Config.put_scoped(:host_seats, [])
    Config.put_scoped(:heavy_runs, 1)
    seat(16, nil)
    %{root: tmp}
  end

  defp seat(cpus, partitions) do
    Config.put_scoped(:env, %{
      "GATEHOUSE_SEAT_CPUS" => "#{cpus}",
      "GATEHOUSE_TEST_PARTITIONS" => partitions,
      "GATEHOUSE_TEST_LANES" => nil,
      "GATEHOUSE_TEST_CASES" => nil
    })
  end

  defp settings!(root, tests) do
    File.write!(Path.join(root, ".gatehouse.exs"), inspect(tests: tests))
  end

  @tag scenario: "testing/FR-1418/S1"
  test "a busy start still splits the lane", %{root: root} do
    Config.put_scoped(:host_seats, [47_000, 46_998])
    assert Lanes.at_once(Unpinned) == 1

    lanes = Lanes.side_by_side_lanes(Unpinned, [], root)

    assert Enum.map(lanes, &elem(&1, 0)) == for(i <- 1..8, do: "test-#{i}of8")

    for {{_name, _dir, args, env}, index} <- Enum.with_index(lanes, 1) do
      assert ["--partitions", "8"] ==
               Enum.drop_while(args, &(&1 != "--partitions")) |> Enum.take(2)

      assert {"MIX_TEST_PARTITION", "#{index}"} == List.keyfind(env, "MIX_TEST_PARTITION", 0)
    end
  end

  @tag scenario: "testing/FR-1418/S2"
  test "the first declared count wins", %{root: root} do
    settings!(root, partitions: 3)
    seat(16, "5")

    assert length(Lanes.side_by_side_lanes(Unpinned, [], root)) == 5
    assert length(Lanes.side_by_side_lanes(PinnedTwo, [], root)) == 2
    assert Lanes.full_run_partitions(Unpinned, root) == 5

    seat(16, nil)
    assert Lanes.full_run_partitions(Unpinned, root) == 3
  end

  @tag scenario: "testing/FR-1418/S3"
  test "auto is held between 2 and 8", %{root: root} do
    settings!(root, partitions: :auto)

    seat(4, nil)
    Config.put_scoped(:host_seats, [47_000, 46_998, 46_996, 46_994])
    assert Lanes.full_run_partitions(Unpinned, root) == 2

    seat(64, nil)
    Config.put_scoped(:host_seats, [])
    Config.put_scoped(:heavy_runs, 1)
    assert Lanes.full_run_partitions(Unpinned, root) == 8

    # Without host seats, the product's own heavy seats divide the CPUs.
    seat(16, nil)
    Config.put_scoped(:heavy_runs, 4)
    assert Lanes.full_run_partitions(Unpinned, root) == 4
  end

  @tag scenario: "testing/FR-1418/S4"
  test "a count of one runs the lane unsplit", %{root: root} do
    settings!(root, partitions: 1)

    assert [{"test", "", args, env}] = Lanes.side_by_side_lanes(Unpinned, [], root)
    refute "--partitions" in args
    refute List.keymember?(env, "MIX_TEST_PARTITION", 0)
  end

  @tag scenario: "testing/FR-1418/S5"
  test "a bad value is refused", %{root: root} do
    settings!(root, partitions: 0)

    error = assert_raise ArgumentError, fn -> Gatehouse.Tests.Settings.get(root) end
    assert error.message =~ "partitions"
    assert error.message =~ "0"

    assert_raise ArgumentError, ~r/partitions.*"8"/, fn ->
      Gatehouse.Tests.Settings.build(root, partitions: "8")
    end
  end

  test "the affected path keeps the old count, the table's or the lanes at once" do
    assert Lanes.partitions(Unpinned) == 1
    assert Lanes.partitions(PinnedTwo) == 2
  end
end
