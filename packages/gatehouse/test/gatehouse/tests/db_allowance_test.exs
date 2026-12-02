defmodule Gatehouse.Tests.DbAllowanceTest do
  @moduledoc """
  A run holds no more database connections at once than
  `GATEHOUSE_DB_CONNECTIONS` allows, pinned lane count or not, and a lane
  held for that room says so (`testing/FR-1525`).
  """
  use ExUnit.Case, async: false
  # protects: a gate's lanes stay within the connections its cluster share allows

  alias Gatehouse.Tests.Lanes

  @gb 1024 * 1024 * 1024

  defmodule Table40 do
    @moduledoc false
    def db_connections, do: 40
  end

  defmodule Bare do
    @moduledoc false
  end

  setup do
    saved =
      for name <- ~w(GATEHOUSE_DB_CONNECTIONS GATEHOUSE_TEST_LANES GATEHOUSE_TEST_CASES),
          do: {name, System.get_env(name)}

    on_exit(fn ->
      for {name, value} <- saved,
          do: if(value, do: System.put_env(name, value), else: System.delete_env(name))
    end)

    for {name, _} <- saved, do: System.delete_env(name)
    :ok
  end

  defp plan(table, env) do
    for {name, value} <- env, do: System.put_env(name, value)
    :persistent_term.erase({Lanes, :budget, table})
    plan = Lanes.budget(table)
    :persistent_term.erase({Lanes, :budget, table})
    for {name, _} <- env, do: System.delete_env(name)
    plan
  end

  # A lane that asks `pool` for a plain slot, tells the test when it holds
  # one, and gives it back on `:done`.
  defp lane(pool, name) do
    me = self()

    pid =
      spawn_link(fn ->
        send(pool, {:take, self(), @gb})
        send(me, {:asked, self()})

        receive do
          :slot -> send(me, {:started, name, self()})
        end

        receive do: (:done -> send(pool, {:give, self()}))
        receive do: (:never -> :ok)
      end)

    receive do: ({:asked, ^pid} -> pid)
  end

  defp status(pool) do
    ref = make_ref()
    send(pool, {:status, self(), ref})
    receive do: ({^ref, status} -> status)
  end

  # Runs `count` lanes through `pool`, giving back the oldest each time no
  # further lane starts; the most lanes held at once and the lanes run.
  defp drain(pool, count) do
    for n <- 1..count, do: lane(pool, n)
    drain(pool, [], 0, 0, nil)
  end

  defp drain(pool, held, most, done, held_by) do
    receive do
      {:started, _name, pid} ->
        held = held ++ [pid]
        drain(pool, held, max(most, length(held)), done + 1, held_by)
    after
      150 ->
        case held do
          [] ->
            {most, done, held_by}

          [oldest | rest] ->
            held_by = held_by || status(pool).held_by
            send(oldest, :done)
            drain(pool, rest, most, done, held_by)
        end
    end
  end

  @tag scenario: "testing/FR-1525/S1"
  test "an allowance of 90 holds the cases of 31 lanes within 45" do
    plan = plan(Bare, [{"GATEHOUSE_DB_CONNECTIONS", "90"}])
    assert plan.db_cases == 45

    pool =
      Lanes.slot_pool(
        cap: 31,
        idle: fn -> nil end,
        free: fn -> 64 * @gb end,
        reserve: 0,
        db_cases: plan.db_cases,
        lane_cases: 10,
        recheck: 20
      )

    {most, done, held_by} = drain(pool, 31)

    assert most * 10 <= 45
    assert most < 31
    assert done == 31
    assert held_by == :db
    assert Lanes.most_at_once(%{peak: 4, held_by: :db}) =~ "held there by DB connections"
  end

  @tag scenario: "testing/FR-1525/S2"
  test "a pinned lane count keeps the allowance too" do
    plan =
      plan(Bare, [{"GATEHOUSE_DB_CONNECTIONS", "40"}, {"GATEHOUSE_TEST_LANES", "8"}])

    assert plan.units == 8
    assert plan.db_cases == 20

    System.put_env("GATEHOUSE_TEST_LANES", "8")
    opts = Lanes.pool_opts(Bare, plan)
    System.delete_env("GATEHOUSE_TEST_LANES")

    assert opts[:units] == 8
    assert opts[:db_cases] == 20

    pool =
      Lanes.slot_pool(
        Keyword.merge(opts, free: fn -> 64 * @gb end, lane_cases: 10, recheck: 20, load: nil)
      )

    {most, done, held_by} = drain(pool, 8)

    assert most * 10 <= 20
    assert done == 8
    assert held_by == :db
  end

  @tag scenario: "testing/FR-1525/S3"
  test "the table's callback wins over the variable, and a bad value bounds nothing" do
    assert plan(Table40, [{"GATEHOUSE_DB_CONNECTIONS", "90"}]).db_cases == 20
    assert plan(Bare, [{"GATEHOUSE_DB_CONNECTIONS", "90"}]).db_cases == 45
    assert plan(Bare, []).db_cases == nil
    assert plan(Bare, [{"GATEHOUSE_DB_CONNECTIONS", "0"}]).db_cases == nil
    assert plan(Bare, [{"GATEHOUSE_DB_CONNECTIONS", "abc"}]).db_cases == nil
  end
end
