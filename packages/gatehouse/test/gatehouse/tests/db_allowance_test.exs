defmodule Gatehouse.Tests.DbAllowanceTest do
  @moduledoc """
  A run holds no more database connections at once than
  `GATEHOUSE_DB_CONNECTIONS` allows, pinned lane count or not, and a lane
  held for that room says so (`testing/FR-1525`).
  """
  use ExUnit.Case, async: true
  # protects: a gate's lanes stay within the connections its cluster share allows

  alias Gatehouse.Config
  alias Gatehouse.Tests.Lanes

  @gb 1024 * 1024 * 1024

  defmodule Table40 do
    @moduledoc false
    def db_connections, do: 40
  end

  defmodule Bare do
    @moduledoc false
  end

  @unset Map.new(
           ~w(GATEHOUSE_DB_CONNECTIONS GATEHOUSE_TEST_LANES GATEHOUSE_TEST_CASES),
           &{&1, nil}
         )

  setup do
    Config.put_scoped(:env, @unset)
  end

  defp plan(table, env) do
    Config.with_scoped(:env, Map.merge(@unset, Map.new(env)), fn ->
      :persistent_term.erase({Lanes, :budget, table})
      plan = Lanes.budget(table)
      :persistent_term.erase({Lanes, :budget, table})
      plan
    end)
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

    opts =
      Config.with_scoped(:env, Map.put(@unset, "GATEHOUSE_TEST_LANES", "8"), fn ->
        Lanes.pool_opts(Bare, plan)
      end)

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

defmodule Gatehouse.Tests.DbAllowanceSizedTest do
  @moduledoc """
  A gate run holds no more database connections than its allowance: the
  lane table's `db_connections/0`, else `GATEHOUSE_DB_CONNECTIONS`, counted
  two a case, bounds the cases of the lanes held together, pinned lane count
  or not, and a lane that waits for that room says so (`testing/FR-1525`,
  design D1 to D3). The pool is driven with injected readers, so no reading
  of this machine paces it.
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1525 - a gate run's lanes stay within the cluster's connections

  alias Gatehouse.Budget
  alias Gatehouse.Config
  alias Gatehouse.Tests.Lanes

  @gb 1024 * 1024 * 1024

  defmodule NoFigure do
    def base_lanes, do: [{"test", "app", [], []}]
  end

  defmodule WithFigure do
    def base_lanes, do: [{"test", "app", [], []}]
    def db_connections, do: 40
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    Config.put_scoped(:root, tmp)
    :ok
  end

  defp env(vars), do: Config.put_scoped(:env, vars)

  # A machine of `cpus` schedulers that reads nothing else, with `connections`.
  defp inputs(connections, cpus \\ 32) do
    %{
      cpus: cpus,
      idle: nil,
      total: nil,
      available: nil,
      disk: nil,
      docker: nil,
      db_connections: connections
    }
  end

  # A lane that asks `pool` for a sized slot, tells the test once it holds
  # one, and gives it back when the test says `:finish`. It returns once the
  # lane has asked, so lanes ask in call order.
  defp lane(pool, name) do
    me = self()

    pid =
      spawn_link(fn ->
        send(pool, {:take, self(), @gb, :sized})
        send(me, {:asked, self()})
        receive do: ({:slot, _cases} -> send(me, {:started, name, self()}))
        receive do: (:finish -> send(pool, {:give, self()}))
        send(me, {:finished, name})
      end)

    receive do: ({:asked, ^pid} -> pid)
  end

  # The `n` lanes that start next, by name: lanes admitted together start
  # in no set order, so the batch is sorted.
  defp started_n(0, acc), do: Enum.sort(acc)

  defp started_n(n, acc) do
    receive do
      {:started, name, pid} -> started_n(n - 1, [{name, pid} | acc])
    after
      5_000 -> Enum.sort(acc)
    end
  end

  defp status(pool) do
    ref = make_ref()
    send(pool, {:status, self(), ref})
    assert_receive {^ref, status}, 1_000
    status
  end

  # Ends the held lanes one at a time, oldest first, each end admitting the
  # next waiting lane, and asserts after each start that the cases held
  # stay within `bound`. Returns the names of the lanes that finished.
  defp drain(pool, running, waiting, cases, bound, finished \\ [])

  defp drain(_pool, [], [], _cases, _bound, finished), do: Enum.reverse(finished)

  defp drain(pool, [{name, pid} | running], waiting, cases, bound, finished) do
    send(pid, :finish)
    assert_receive {:finished, ^name}, 1_000

    {running, waiting} =
      case waiting do
        [] ->
          {running, []}

        [_next | rest] ->
          [started] = started_n(1, [])
          {running ++ [started], rest}
      end

    assert length(status(pool).held) * cases <= bound
    drain(pool, running, waiting, cases, bound, [name | finished])
  end

  @tag scenario: "testing/FR-1525/S1"
  test "31 lanes of a pool of 10 do not start together on an allowance of 90" do
    env(%{"GATEHOUSE_DB_CONNECTIONS" => "90"})
    connections = Lanes.db_connections(NoFigure)
    plan = Budget.plan(inputs(connections), units: 3, total: 31)
    assert %{cases: 10, db_cases: 45} = plan

    # 32 slots, idle cores for all 31 lanes, memory for all; the lanes run
    # the plan's 10 cases each (`testing/FR-1525`, design D2).
    pool =
      Lanes.slot_pool(
        cap: 32,
        idle: fn -> 64 end,
        free: fn -> 64 * @gb end,
        reserve: 0,
        headroom: 2,
        settle: 60_000,
        recheck: 50,
        lane_cases: plan.cases,
        db_cases: plan.db_cases
      )

    names = Enum.to_list(1..31)
    for name <- names, do: lane(pool, name)

    first = started_n(4, [])
    assert Enum.map(first, &elem(&1, 0)) == [1, 2, 3, 4]
    refute_receive {:started, _, _}, 300
    assert length(status(pool).held) * plan.cases <= 45

    assert drain(pool, first, Enum.drop(names, 4), plan.cases, 45) == names

    status = status(pool)
    assert status.peak * plan.cases <= 45
    assert Lanes.most_at_once(status) == "  most items at once 4, held there by DB connections"
  end

  @tag scenario: "testing/FR-1525/S2"
  test "a pinned lane count keeps the allowance" do
    env(%{"GATEHOUSE_TEST_LANES" => "8", "GATEHOUSE_DB_CONNECTIONS" => "40"})
    plan = Budget.plan(inputs(Lanes.db_connections(NoFigure)), units: 8, total: 80)
    assert %{units: 8, cases: 10, db_cases: 20} = plan

    opts = Lanes.pool_opts(NoFigure, plan)
    assert opts[:units] == 8
    pool = Lanes.slot_pool(Keyword.merge(opts, load: nil, free: fn -> nil end, recheck: 50))

    names = Enum.to_list(1..8)
    for name <- names, do: lane(pool, name)

    first = started_n(2, [])
    assert Enum.map(first, &elem(&1, 0)) == [1, 2]
    refute_receive {:started, _, _}, 300

    assert drain(pool, first, Enum.drop(names, 2), plan.cases, 20) == names

    status = status(pool)
    assert status.peak * plan.cases <= 20
    assert Lanes.most_at_once(status) == "  most items at once 2, held there by DB connections"
  end

  @tag scenario: "testing/FR-1525/S3"
  test "a table's own figure wins and no figure leaves the run as it was" do
    env(%{"GATEHOUSE_DB_CONNECTIONS" => "90"})
    assert Lanes.db_connections(WithFigure) == 40
    assert Budget.plan(inputs(Lanes.db_connections(WithFigure))).db_cases == 20

    assert Lanes.db_connections(NoFigure) == 90
    assert Budget.plan(inputs(Lanes.db_connections(NoFigure))).db_cases == 45

    env(%{"GATEHOUSE_DB_CONNECTIONS" => nil})
    assert Lanes.db_connections(NoFigure) == nil
    plan = Budget.plan(inputs(Lanes.db_connections(NoFigure)), units: 3, total: 30)
    assert plan.db_cases == nil

    # Without a figure the pool admits as before: three lanes of 10 together.
    env(%{"GATEHOUSE_TEST_LANES" => "3", "GATEHOUSE_DB_CONNECTIONS" => nil})
    opts = Lanes.pool_opts(NoFigure, plan)
    assert opts[:db_cases] == nil
    pool = Lanes.slot_pool(Keyword.merge(opts, load: nil, free: fn -> nil end, recheck: 50))
    for name <- 1..3, do: lane(pool, name)
    assert length(started_n(3, [])) == 3

    for value <- ["0", "abc"] do
      env(%{"GATEHOUSE_DB_CONNECTIONS" => value})
      assert Lanes.db_connections(NoFigure) == nil
      assert Budget.plan(inputs(Lanes.db_connections(NoFigure))).db_cases == nil
    end
  end
end
