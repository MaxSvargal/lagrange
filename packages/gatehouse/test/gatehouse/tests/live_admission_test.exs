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

  # Holds the reader until the test sends `idle` `:go`, so the takes sent
  # meanwhile all wait before the pool reads it and share its room.
  defp hold(idle), do: Agent.cast(idle, fn value -> receive do: (:go -> value) end)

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

  # A lane process that asks `pool` for a slot and tells the test when it has
  # one. It returns once the lane has asked, so lanes ask in call order. A
  # `:plain` lane takes an unsized slot, which holds no granted cores
  # (`testing/FR-1492`), so it counts one core until it reports.
  defp lane(pool, name, kind \\ :sized) do
    me = self()

    pid =
      spawn_link(fn ->
        if kind == :sized,
          do: send(pool, {:take, self(), @gb, :sized}),
          else: send(pool, {:take, self(), @gb})

        send(me, {:asked, self()})

        receive do
          {:slot, cases} -> send(me, {:started, name, cases})
          :slot -> send(me, {:started, name, nil})
        end

        receive do: (:never -> :ok)
      end)

    receive do: ({:asked, ^pid} -> pid)
  end

  # The lanes that started within `timeout`, sorted: the pool admits in
  # asking order, but each lane tells the test from its own process, so the
  # tellings can arrive in any order.
  defp started(timeout), do: timeout |> tellings() |> Enum.sort()

  defp tellings(timeout) do
    receive do
      {:started, name, _cases} -> [name | tellings(timeout)]
    after
      timeout -> []
    end
  end

  # testing/FR-1294: the lanes that started, once `n` have told the test. The
  # ceiling only ends a hung run; a sixth lane is a quiescence check after.
  defp started_n(n, acc \\ [])
  defp started_n(0, acc), do: Enum.sort(acc)

  defp started_n(n, acc) do
    receive do
      {:started, name, _cases} -> started_n(n - 1, [name | acc])
    after
      60_000 -> Enum.sort(acc)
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
    freed_cores(100)
  end

  # testing/FR-1294/S3: the pool rechecks once a second, a loaded host's pace.
  # The five lanes start when it does, not inside a 250 ms window.
  @tag scenario: "testing/FR-1294/S3"
  test "cores that free mid-step start the queued lanes however late the recheck" do
    freed_cores(1_000)
  end

  defp freed_cores(recheck) do
    idle = reader(2)
    pool = pool(idle, recheck: recheck)

    lane(pool, :running)
    assert started(200) == [:running]

    for n <- 1..7, do: lane(pool, n, :plain)
    assert started(300) == []

    # The running lane is past its settle window and goes on.
    wait(1_000)
    Agent.update(idle, fn _ -> 8 end)

    assert started_n(5) == [1, 2, 3, 4, 5]
    assert started(400) == []
  end

  @tag scenario: "testing/FR-1242/S2"
  test "a busy machine admits no more and says so" do
    idle = reader(1)
    pool = pool(idle)

    running = lane(pool, :running)
    assert started(200) == [:running]
    a = lane(pool, :a)
    b = lane(pool, :b)
    assert started(400) == []

    ref = make_ref()
    send(pool, {:status, self(), ref})
    assert_receive {^ref, %{held: [^running], waiting: [^a, ^b], idle: 1}}

    line = Lanes.progress_line(pool, [{"r", running}, {"a", a}, {"b", b}], 60)
    assert line == "  [60s] running: r; waiting: a, b; 1 idle core"
  end

  # The host of testing/FR-1312/S1: no idle core, 12 owed to the run's
  # slice. The slice's room holds 4 lanes of 1 GB; the settle window outlasts
  # the test, so the room the admitted lanes take stays counted.
  @tag scenario: "testing/FR-1312/S4"
  test "memory still binds a slice owed most of the host" do
    idle = reader({0, 12})
    pool = pool(idle, free: fn -> 4 * @gb end, settle: 60_000)

    hold(idle)
    lanes = for n <- 1..10, do: {"l#{n}", lane(pool, n)}
    send(idle, :go)
    assert started_n(4) == [1, 2, 3, 4]
    assert started(300) == []

    ref = make_ref()
    send(pool, {:status, self(), ref})
    assert_receive {^ref, %{idle: 12} = status}
    assert Lanes.most_at_once(status) == "  most items at once 4, held there by memory"

    line = Lanes.progress_line(pool, lanes, 60)

    assert line ==
             "  [60s] running: l1, l2, l3, l4; waiting: l5, l6, l7, l8, l9, l10; 0 idle cores (12 owed)"
  end

  # The step's clock is injected, so 300 s of a queue beside idle cores pass at once.
  defp clock do
    {:ok, agent} = Agent.start_link(fn -> 0 end)
    agent
  end

  defp step_load(pool, clock) do
    Agent.update(clock, fn _ -> 300_000 end)
    ref = make_ref()
    send(pool, {:status, self(), ref})
    assert_receive {^ref, %{idle_queued: idle_queued}}
    %{cpu_ms: 1_020_000, wall_ms: 600_000, idle_queued_ms: idle_queued}
  end

  @tag scenario: "testing/FR-1242/S5"
  test "idle cores beside a queue warn the step" do
    queued_clock = clock()
    queued = pool(reader(8), cap: 1, clock: fn -> Agent.get(queued_clock, & &1) end)
    # The running lane holds the one slot before the others ask, so the
    # spawn order cannot hand it to one of them.
    lane(queued, :running)
    assert started(200) == [:running]
    lane(queued, :a)
    lane(queued, :b)
    assert started(200) == []

    assert {:warned, detail, %{"cpu_wall" => 1.7, "idle_queued_seconds" => 300}} =
             Lanes.step_load(step_load(queued, queued_clock), 6)

    assert detail =~ "1.7 cores"
    assert detail =~ "target of 6"
    assert detail =~ "300 s"

    empty_clock = clock()
    empty = pool(reader(8), clock: fn -> Agent.get(empty_clock, & &1) end)
    lane(empty, :running)
    assert started(200) == [:running]

    assert {:ok, %{"cpu_wall" => 1.7, "idle_queued_seconds" => 0}} =
             Lanes.step_load(step_load(empty, empty_clock), 6)
  end

  @tag scenario: "testing/FR-1242/S4"
  test "a lane started later on an idler machine runs more cases" do
    idle = reader(4)
    pool = pool(idle, settle: 200, headroom: 0)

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
    idle = reader(64)
    pool = pool(idle, cap: 2)

    hold(idle)
    for n <- 1..3, do: lane(pool, n)
    send(idle, :go)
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
    pool = pool(reader(12), db_cases: 20, headroom: 0, settle: 50)

    lane(pool, :a)
    assert_receive {:started, :a, 18}, 200
    wait(100)
    lane(pool, :b)
    assert_receive {:started, :b, 2}, 300
    wait(100)
    lane(pool, :c)
    refute_receive {:started, :c, _}, 300
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a step's CPU time reads from its control group and its lanes' samples",
       %{tmp_dir: root} do
    group = "/system.slice/lagrange-prepush-1.service"
    File.mkdir_p!(Path.join(root, "proc/self"))
    File.write!(Path.join(root, "proc/self/cgroup"), "0::#{group}\n")
    File.mkdir_p!(Path.join([root, "sys/fs/cgroup", group]))

    File.write!(
      Path.join([root, "sys/fs/cgroup", group, "cpu.stat"]),
      "usage_usec 1234567\nuser_usec 1000000\n"
    )

    assert Gatehouse.Budget.cpu_usage(root) == 1_234_567

    assert Gatehouse.Tests.Watch.cpu_ms("01:02:03") == 3_723_000
    assert Gatehouse.Tests.Watch.cpu_ms("1-00:00:01") == 86_401_000
    assert Gatehouse.Tests.Watch.cpu_ms("0:01.50") == 1_500
  end
end
