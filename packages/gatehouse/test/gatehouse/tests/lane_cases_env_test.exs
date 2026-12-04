defmodule Gatehouse.Tests.LaneCasesEnvTest do
  @moduledoc """
  Each lane carries `GATEHOUSE_LANE_CASES`, the `--max-cases` it starts
  with after its admission resized it, so a product sizes its database pool
  from it; a pinned case total is spread over a full run's partitions, not
  over the start reading's lanes at once (`testing/FR-1419`, design D2).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1419 - a partition's database pool matches the cases it runs

  alias Gatehouse.Config
  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Unpinned do
    def base_lanes, do: [{"test", "app", [], []}]
    def split(_name), do: :single
  end

  defmodule PinnedTotal do
    def base_lanes, do: [{"test", "app", [], []}]
    def split(_name), do: :partitioned
    def partitions, do: 8
    def cases, do: 32
  end

  # A `mix` that records its lane's partition, `GATEHOUSE_LANE_CASES` and arguments.
  @stub """
  #!/bin/sh
  echo "${MIX_TEST_PARTITION:-0} ${GATEHOUSE_LANE_CASES:-unset} $*" >> "$RECORD"
  echo "1 test, 0 failures"
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(root, "app"))
    File.write!(Path.join(bin, "mix"), @stub)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)

    # The start reading: 2 lanes at once, 3 cases each.
    for table <- [Unpinned, PinnedTotal] do
      :persistent_term.put({Lanes, :budget, table}, %{
        units: 2,
        cases: 3,
        idle: 4,
        db_cases: nil,
        reason: "lanes 2"
      })
    end

    Config.put_scoped(:root, root)
    Config.put_scoped(:env, %{"GATEHOUSE_TEST_PARTITIONS" => nil, "GATEHOUSE_TEST_CASES" => nil})
    record = Path.join(tmp, "record")
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"RECORD", record}]
    %{root: root, record: record, env: env}
  end

  # A pool that admits every sized lane with `cases`.
  defp pool(cases) do
    pid =
      spawn(fn ->
        Stream.repeatedly(fn ->
          receive do
            {:take, lane, _cost, :sized, _scenarios, _settle} -> send(lane, {:slot, cases})
            {:take, lane, _cost, :sized} -> send(lane, {:slot, cases})
            {:status, from, ref} -> send(from, {ref, %{}})
            _other -> :ok
          end
        end)
        |> Stream.run()
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    pid
  end

  defp run(lanes, table, root, cases) do
    Lanes.run(lanes, nil,
      root: root,
      table: table,
      compile: false,
      compile_lanes: false,
      metered: false,
      slots: pool(cases)
    )
  end

  defp rows(record) do
    record
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split/1)
    |> Enum.sort()
  end

  defp max_cases(args), do: args |> Enum.drop_while(&(&1 != "--max-cases")) |> Enum.at(1)

  @tag scenario: "testing/FR-1419/S1"
  test "the variable matches the admitted cases", %{root: root, record: record, env: env} do
    lanes =
      for {name, dir, args, lane_env} <- Lanes.side_by_side_lanes(Unpinned, [], root),
          do: {name, dir, args, env ++ lane_env}

    assert [{"test", "app", args, _}] = lanes
    assert max_cases(args) == "3"

    run(lanes, Unpinned, root, 6)

    assert [["0", "6", "test" | args]] = rows(record)
    assert max_cases(args) == "6"
  end

  @tag scenario: "testing/FR-1419/S2"
  test "a pinned total is spread over the partitions", %{root: root, record: record, env: env} do
    assert Lanes.at_once(PinnedTotal) == 2

    lanes =
      for {name, dir, args, lane_env} <- Lanes.side_by_side_lanes(PinnedTotal, [], root),
          do: {name, dir, args, env ++ lane_env}

    assert length(lanes) == 8
    for {_name, _dir, args, _env} <- lanes, do: assert(max_cases(args) == "4")

    run(lanes, PinnedTotal, root, 9)

    rows = rows(record)
    assert Enum.map(rows, &hd/1) == for(i <- 1..8, do: "#{i}")

    for [_partition, cases, "test" | args] <- rows do
      assert cases == "4"
      assert max_cases(args) == "4"
    end
  end
end
