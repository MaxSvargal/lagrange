defmodule Gatehouse.BudgetSchedulersTest do
  # protects: every child VM of a gate or test lane runs on its seat's share of
  # the cores (`+S N:N`), an operator's `+S` is kept, and the setting turns the
  # bound off without dropping the busy-wait flags (`testing/FR-1284`).
  # Sync: node_global -- it erases the node's started-aflags term, which every child env of a gate reads.
  use ExUnit.Case, async: false

  alias Gatehouse.Budget

  @quiet "+sbwt none +sbwtdcpu none +sbwtdio none"
  @key {Gatehouse.Budget.Schedulers, :started_aflags}

  defp aflags(env, units, opts \\ []) do
    env
    |> Budget.child_env(units, Keyword.merge([cpus: 16], opts))
    |> List.keyfind("ERL_AFLAGS", 0)
    |> elem(1)
  end

  defp count(text, word), do: length(String.split(text, word)) - 1

  @tag scenario: "testing/FR-1284/S1"
  test "the share follows the seats and the units, two at least" do
    first = aflags(%{"GATEHOUSE_SEATS" => "32"}, 3)
    second = aflags(%{"GATEHOUSE_SEATS" => "4"}, 1)
    third = aflags(%{}, 2)

    assert first == "+S 2:2 " <> @quiet
    assert second == "+S 4:4 " <> @quiet
    assert third == "+S 8:8 " <> @quiet

    for flags <- [first, second, third] do
      assert count(flags, "+sbwt none") == 1
      assert count(flags, "+S ") == 1
    end
  end

  @tag scenario: "testing/FR-1284/S1"
  test "vm_flags is the one place the words are built" do
    assert Budget.vm_flags(cpus: 16, seats: 4, units: 1, setting: :share) == "+S 4:4 " <> @quiet
    assert Budget.vm_flags(cpus: 16, seats: 4, units: 1, setting: :off) == @quiet
  end

  @tag scenario: "testing/FR-1284/S2"
  test "an operator's +S is kept once and no other is added" do
    flags = aflags(%{"ERL_AFLAGS" => "+S 6:6"}, 2)

    assert flags == "+S 6:6 " <> @quiet
    assert count(flags, "+S ") == 1
  end

  @tag scenario: "testing/FR-1284/S2"
  test "a second call in one VM keeps the operator's value, not the first call's" do
    started = :persistent_term.get(@key, :none)

    on_exit(fn ->
      if started == :none,
        do: :persistent_term.erase(@key),
        else: :persistent_term.put(@key, started)
    end)

    exported = fn env, units ->
      env
      |> Budget.started_child_env(units)
      |> Enum.reduce(env, fn {k, v}, acc -> Map.put(acc, k, v) end)
    end

    # An operator's +S: the second call sees the first call's write and still keeps it.
    :persistent_term.erase(@key)
    first = exported.(%{"ERL_AFLAGS" => "+S 6:6"}, nil)
    second = exported.(first, 3)
    assert first["ERL_AFLAGS"] == "+S 6:6 " <> @quiet
    assert second["ERL_AFLAGS"] == first["ERL_AFLAGS"]

    # No operator's +S: the first call's own +S is replaced by the lane's share.
    :persistent_term.erase(@key)
    env = %{"GATEHOUSE_SEATS" => "1"}
    wrote = exported.(env, nil)
    lane = exported.(wrote, 2)
    share = max(div(System.schedulers_online(), 2), 2)
    assert count(lane["ERL_AFLAGS"], "+S ") == 1
    assert count(lane["ERL_AFLAGS"], "+sbwt none") == 1
    assert lane["ERL_AFLAGS"] =~ "+S #{share}:#{share} "
  end

  @tag scenario: "testing/FR-1284/S3"
  test "the setting and the env turn the bound off or pin it" do
    off = aflags(%{}, 3, setting: :off)
    env_off = aflags(%{"GATEHOUSE_VM_SCHEDULERS" => "off"}, 3)
    pinned = aflags(%{}, 3, setting: 3)

    assert off == @quiet
    assert env_off == @quiet
    assert pinned == "+S 3:3 " <> @quiet
  end

  @tag scenario: "testing/FR-1284/S3"
  test "a setting that is none of share, off or a positive integer fails loud" do
    assert_raise ArgumentError, ~r/vm_schedulers:/, fn -> aflags(%{}, 1, setting: "many") end
    assert_raise ArgumentError, ~r/vm_schedulers:/, fn -> aflags(%{}, 1, setting: 0) end
  end

  @tag scenario: "testing/FR-1284/S3"
  test "the env wins over the file's setting" do
    assert aflags(%{"GATEHOUSE_VM_SCHEDULERS" => "off"}, 3, setting: 5) == @quiet
    assert aflags(%{"GATEHOUSE_VM_SCHEDULERS" => "5"}, 3, setting: :off) == "+S 5:5 " <> @quiet
  end

  @tag scenario: "testing/FR-1478/S2"
  test "no budget falls back to the heavy seats, and GATEHOUSE_SEATS wins" do
    assert aflags(%{"GATEHOUSE_HEAVY_RUNS" => "3"}, nil, cpus: 32) == "+S 10:10 " <> @quiet

    assert aflags(%{"GATEHOUSE_HEAVY_RUNS" => "3", "GATEHOUSE_SEATS" => "4"}, nil, cpus: 32) ==
             "+S 8:8 " <> @quiet

    assert aflags(%{"GATEHOUSE_HEAVY_RUNS" => "1"}, nil, cpus: 32) == "+S 32:32 " <> @quiet
  end

  @tag scenario: "testing/FR-1478/S2"
  test "a budget over the run's weight gives the seats before the heavy runs" do
    heavy = %{"GATEHOUSE_BUDGET_CORES" => "40", "GATEHOUSE_RUN_WEIGHT" => "13"}
    light = %{heavy | "GATEHOUSE_RUN_WEIGHT" => "4"}
    heavy_runs = %{"GATEHOUSE_HEAVY_RUNS" => "8"}

    assert aflags(Map.merge(heavy_runs, heavy), nil, cpus: 32) == "+S 10:10 " <> @quiet
    assert aflags(Map.merge(heavy_runs, light), nil, cpus: 32) == "+S 3:3 " <> @quiet

    assert aflags(Map.delete(heavy, "GATEHOUSE_RUN_WEIGHT"), nil, cpus: 32) ==
             "+S 32:32 " <> @quiet
  end

  @tag scenario: "testing/FR-1478/S3"
  test "the plan of a bounded gate VM reads its share, not the host" do
    env = %{"GATEHOUSE_BUDGET_CORES" => "40", "GATEHOUSE_RUN_WEIGHT" => "13"}
    [_, share] = Regex.run(~r/\+S (\d+):/, aflags(env, nil, cpus: 32))
    share = String.to_integer(share)

    inputs = fn cpus ->
      %{
        cpus: cpus,
        idle: nil,
        total: nil,
        available: nil,
        disk: nil,
        docker: nil,
        db_connections: nil
      }
    end

    bounded = Budget.plan(inputs.(share), disk_floor: 0)
    host = Budget.plan(inputs.(32), disk_floor: 0)

    assert bounded.reason =~ "of 10 schedulers"
    assert bounded.units * bounded.cases <= Budget.lane_cases(10)
    assert host.units * host.cases > Budget.lane_cases(10)
  end
end
