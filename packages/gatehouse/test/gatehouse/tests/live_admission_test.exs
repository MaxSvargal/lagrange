defmodule Gatehouse.Tests.LiveAdmissionTest do
  @moduledoc """
  The slot pool admits lanes by live idle cores and free memory, within the
  machine cap, and sizes each lane's `--max-cases` when it starts
  (`testing/FR-1242`, design D1). The pool is driven with injected idle and
  free-memory readers, so no reading of this machine paces it.
  """
  use ExUnit.Case, async: true
  # protects: a gate starts lanes as cores free and sizes each at its start

  alias Gatehouse.Tests.Lanes

  @gb 1024 * 1024 * 1024

  defp reader(value) do
    {:ok, agent} = Agent.start_link(fn -> value end)
    agent
  end

  defp pool(idle, opts \\ []) do
    Lanes.slot_pool(
      Keyword.merge(
        [
          cap: 16,
          idle: fn -> Agent.get(idle, & &1) end,
          free: fn -> 64 * @gb end,
          reserve: 0,
          headroom: 2,
          settle: 1_000,
          recheck: 100
        ],
        opts
      )
    )
  end

  # A lane process that asks `pool` for a slot and tells the test when it has one.
  defp lane(pool, name) do
    me = self()

    spawn_link(fn ->
      send(pool, {:take, self(), @gb, :sized})
      receive do: ({:slot, cases} -> send(me, {:started, name, cases}))
      receive do: (:never -> :ok)
    end)
  end

  defp started(timeout) do
    receive do
      {:started, name, _cases} -> [name | started(timeout)]
    after
      timeout -> []
    end
  end

  defp wait(ms) do
    receive do
    after
      ms -> :ok
    end
  end

  # The scenario's step began on a 5-of-16 reading that sized one lane. Five
  # idle with a headroom of 2 already admits a second lane under the rule, so
  # the busy phase reads 2 idle, where the seven cannot start.
  @tag scenario: "testing/FR-1242/S1"
  test "cores that free mid-step start more lanes" do
    idle = reader(2)
    pool = pool(idle)

    lane(pool, :running)
    assert started(200) == [:running]

    for n <- 1..7, do: lane(pool, n)
    assert started(300) == []

    # The running lane is past its settle window and goes on.
    wait(1_000)
    Agent.update(idle, fn _ -> 8 end)

    assert started(250) == [1, 2, 3, 4, 5]
    assert started(400) == []
  end

  @tag scenario: "testing/FR-1242/S2"
  test "a busy machine admits no more and says so" do
    idle = reader(1)
    pool = pool(idle)

    lane(pool, :running)
    assert started(200) == [:running]
    lane(pool, :a)
    lane(pool, :b)
    assert started(400) == []

    ref = make_ref()
    send(pool, {:status, self(), ref})
    assert_receive {^ref, %{held: [_], waiting: [_, _], idle: 1}}
  end

  @tag scenario: "testing/FR-1242/S4"
  test "a lane started later on an idler machine runs more cases" do
    idle = reader(4)
    pool = pool(idle, settle: 200)

    a = lane(pool, :a)
    assert_receive {:started, :a, a_cases}, 200
    send(pool, {:give, a})

    wait(300)
    Agent.update(idle, fn _ -> 12 end)
    lane(pool, :b)
    assert_receive {:started, :b, b_cases}, 300

    assert b_cases == 3 * a_cases

    assert Lanes.resize(["mix", "test", "--max-cases", "5", "test/a_test.exs"], b_cases, 5) ==
             ["mix", "test", "--max-cases", "#{b_cases}", "test/a_test.exs"]

    assert Lanes.resize(["mix", "test", "--max-cases", "3"], b_cases, 5) ==
             ["mix", "test", "--max-cases", "3"]
  end

  test "the machine cap holds however many cores are idle" do
    pool = pool(reader(64), cap: 2)

    for n <- 1..3, do: lane(pool, n)
    assert started(300) == [1, 2]
  end

  test "a pinned count keeps the fixed ceiling and the lane's own cases" do
    pool = Lanes.slot_pool(units: 1, free: fn -> nil end)
    lane(pool, :a)
    assert_receive {:started, :a, nil}, 200
    lane(pool, :b)
    refute_receive {:started, :b, _}, 200
  end

  test "the database bound caps the cases of the lanes together" do
    pool = pool(reader(12), db_cases: 20)

    lane(pool, :a)
    assert_receive {:started, :a, 18}, 200
    lane(pool, :b)
    assert_receive {:started, :b, 2}, 300
    lane(pool, :c)
    refute_receive {:started, :c, _}, 300
  end
end
