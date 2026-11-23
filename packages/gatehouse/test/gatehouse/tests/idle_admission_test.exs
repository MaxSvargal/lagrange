defmodule Gatehouse.Tests.IdleAdmissionTest do
  @moduledoc """
  The slot pool reads the idle cores as their mean over the last
  `admission_window` samples and counts a lane in its settle window by the
  cores it used, and costs a lane its directory's recorded peak
  (`testing/FR-1305`, design D4); a sized lane holds the cores its cases
  were computed from through its directory's longest start overhead
  (`testing/FR-1492`). The sampler is fed a series of readings and the
  peaks are read over a fake `/proc`, so no reading of this machine paces it.
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1305: one quiet or busy second neither stalls nor floods the lane
  # queue, and a lane starting up idle counts the cores it uses, not a whole core;
  # a directory whose lanes peaked low starts beside a held lane, not on the fallback cost
  # protects: testing/FR-1492: lanes starting together hold no more than the idle cores
  # less the headroom, and a quiet start keeps its cores through its start overhead

  alias Gatehouse.Budget
  alias Gatehouse.Tests.{Lanes, Store}

  @mb 1024 * 1024

  @gb 1024 * 1024 * 1024
  @cpus 16

  # A reader of the sampler fed `series` (idle cores of 16), a reading each
  # 10 ms; the sampler blocks after its series, so the reader keeps it.
  defp series_reader(series) do
    me = self()
    {:ok, feed} = Agent.start_link(fn -> series end)

    sample = fn ->
      case Agent.get_and_update(feed, fn list -> {list, Enum.drop(list, 1)} end) do
        [cores | _] ->
          cores / @cpus

        [] ->
          send(me, :series_done)
          receive do: (:never -> nil)
      end
    end

    reader = Gatehouse.Budget.idle_reader(@cpus, sample: sample, cadence: 10, window: 5)
    assert_receive :series_done, 5_000
    reader
  end

  defp clock do
    {:ok, agent} = Agent.start_link(fn -> 0 end)
    agent
  end

  defp pool(reader, opts \\ []) do
    Lanes.slot_pool(
      Keyword.merge(
        [
          cap: @cpus,
          idle: reader,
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
  # one. It returns once the lane has asked, so lanes ask in call order.
  # `take` is `:sized`, `:plain` (an unsized slot, holding no granted cores)
  # or a sized lane's own settle window in ms, as the runner's take names it.
  defp lane(pool, name, cost \\ @gb, take \\ :sized) do
    me = self()

    pid =
      spawn_link(fn ->
        case take do
          :sized -> send(pool, {:take, self(), cost, :sized})
          :plain -> send(pool, {:take, self(), cost})
          settle -> send(pool, {:take, self(), cost, :sized, nil, settle})
        end

        send(me, {:asked, self()})

        receive do
          {:slot, cases} -> send(me, {:started, name, cases})
          :slot -> send(me, {:started, name, nil})
        end

        receive do: (:never -> :ok)
      end)

    receive do: ({:asked, ^pid} -> pid)
  end

  defp started(timeout), do: timeout |> tellings() |> Enum.sort()

  defp tellings(timeout) do
    receive do
      {:started, name, _cases} -> [name | tellings(timeout)]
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

  # The pool's state after every message the test sent before it.
  defp status(pool) do
    ref = make_ref()
    send(pool, {:status, self(), ref})
    assert_receive {^ref, status}
    status
  end

  @tag scenario: "testing/FR-1305/S1"
  test "the measured stall admits" do
    reader = series_reader([9, 9, 8, 7, 2])
    assert reader.() == 7

    pool = pool(reader)
    lane(pool, :running)
    assert started(200) == [:running]

    # The running lane is past its settle window and goes on.
    wait(1_100)
    lane(pool, :waiting)
    assert started(300) == [:waiting]
  end

  @tag scenario: "testing/FR-1305/S2"
  test "a settling lane counts what it uses" do
    reader = series_reader([6, 6, 6, 6, 6])
    clock = clock()
    pool = pool(reader, settle: 30_000, clock: fn -> Agent.get(clock, & &1) end)

    settling = for n <- 1..3, do: lane(pool, n, @gb, :plain)
    assert started(300) == [1, 2, 3]

    # 10 s into the settle window each lane used 4 s of CPU: 0.4 cores.
    Agent.update(clock, fn _ -> 10_000 end)
    for lane <- settling, do: send(pool, {:cpu, lane, 4_000})
    assert %{held: held} = status(pool)
    assert length(held) == 3

    # 6 idle, less 1.2 for the settling lanes and 1 for the fourth, leaves 3.8.
    lane(pool, 4)
    assert started(300) == [4]
  end

  # The report S2's lanes send: a lane's command tells the pool its CPU time
  # at each sample of its process tree. The spin stops at 3 s of its own CPU
  # time, not of the wall clock, so a loaded host only makes it run longer.
  @tag scenario: "testing/FR-1305/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a lane's command reports the CPU time it used", %{tmp_dir: dir} do
    spin =
      ~S|while :; do for i in {1..20000}; do :; done; times > cpu; read u _ < cpu; | <>
        ~S|u=${u%s}; s=${u#*m}; [ $(( ${u%%m*} * 60 + ${s%.*} )) -ge 3 ] && break; done|

    lane = make_ref()

    assert {0, _peak, :ok} =
             Gatehouse.Tests.Watch.cmd(["bash", "-c", spin], cd: dir, usage: {self(), lane})

    reports = reports(lane)
    assert length(reports) >= 2
    assert Enum.max(reports) >= 1_000, inspect(reports)
  end

  defp reports(lane) do
    receive do
      {:cpu, ^lane, ms} -> [ms | reports(lane)]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1305/S3"
  test "a busy host still waits" do
    reader = series_reader([0, 0, 0, 1, 9])
    assert reader.() == 2

    pool = pool(reader)
    running = lane(pool, :running)
    assert started(200) == [:running]

    wait(1_100)
    waiting = lane(pool, :waiting)
    assert started(300) == []

    line = Lanes.progress_line(pool, [{"r", running}, {"w", waiting}], 60)
    assert line == "  [60s] running: r; waiting: w; 2 idle cores"
  end

  defp write!(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag scenario: "testing/FR-1305/S4"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a recorded peak replaces the fallback cost", %{tmp_dir: dir} do
    # The lane's OS process peaked at 600 MB; the step's own VM at 3 GB.
    write!(dir, "proc/4242/status", "Name:\tbeam.smp\nVmHWM:\t  614400 kB\nVmRSS:\t 1024 kB\n")
    write!(dir, "proc/self/status", "Name:\tbeam.smp\nVmHWM:\t 3145728 kB\n")
    store = Path.join(dir, "store/passes")
    Lanes.record_peak(store, "apps/low", Budget.peak_rss(4242, dir))

    peaks = Lanes.lane_peaks(store)
    low = Lanes.lane_cost(peaks, "apps/low", 2 * @gb)
    unknown = Lanes.lane_cost(peaks, "apps/new", 2 * @gb)

    # 1.5 GB free above the reserve, one lane running past its settle window.
    pool =
      Lanes.slot_pool(
        cap: @cpus,
        idle: fn -> 12 end,
        free: fn -> div(3 * @gb, 2) end,
        reserve: 0,
        headroom: 2,
        settle: 50,
        recheck: 100
      )

    lane(pool, :running)
    assert started(200) == [:running]
    wait(100)

    lane(pool, :low, low)
    lane(pool, :unknown, unknown)

    assert started(400) == [:low]
    assert low == 600 * @mb
  end

  defp granted(timeout) do
    receive do
      {:started, name, cases} -> [{name, cases} | granted(timeout)]
    after
      timeout -> []
    end
  end

  # An idle reader of `cores` that answers once the test sends it `:go`, so
  # the takes sent meanwhile all wait before the pool reads it.
  defp gated(cores) do
    {:ok, idle} = Agent.start_link(fn -> cores end)
    Agent.cast(idle, fn cores -> receive do: (:go -> cores) end)
    {idle, fn -> Agent.get(idle, & &1) end}
  end

  @tag scenario: "testing/FR-1492/S1"
  test "the first pass admits within the idle cores" do
    {idle, reader} = gated(16)
    pool = pool(reader, settle: 60_000)
    for n <- 1..7, do: lane(pool, n)
    send(idle, :go)

    # 16 idle less the headroom of 2 leave 14, an even share of 2 for each of
    # the seven, so all seven start on the cases of 2 cores and hold 14.
    assert granted(300) |> Enum.sort() == for(n <- 1..7, do: {n, Budget.lane_cases(2)})
    assert %{held: held, waiting: [], settling: settling} = status(pool)
    assert length(held) == 7
    assert settling <= 14
  end

  test "a finished lane gives back the cores it was granted" do
    pool = pool(fn -> 16 end, settle: 60_000)
    lane(pool, :keep, @gb, :plain)
    big = lane(pool, :big)
    assert started(200) == [:big, :keep]

    lane(pool, :next)
    assert started(200) == []

    send(pool, {:give, big})
    assert started(200) == [:next]
  end

  @tag scenario: "testing/FR-1492/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a quiet start keeps its cores until its overhead passes", %{tmp_dir: dir} do
    store = Path.join(dir, "store/passes")
    Store.record_duration(store, "apps/browser", :boot, 90_000)
    Store.record_duration(store, "apps/browser", :boot, 61_000)
    settle = Lanes.lane_settle(Store.samples(store, :boot), "apps/browser")
    assert settle == 90_000

    clock = clock()
    pool = pool(fn -> 16 end, settle: 30_000, clock: fn -> Agent.get(clock, & &1) end)

    starting = lane(pool, :starting, @gb, settle)
    assert started(200) == [:starting]

    # 40 s in, past the configured window, the lane used 0.2 cores.
    Agent.update(clock, fn _ -> 40_000 end)
    send(pool, {:cpu, starting, 8_000})
    lane(pool, :further, @gb, settle)
    assert started(300) == []

    Agent.update(clock, fn _ -> 91_000 end)
    assert started(300) == [:further]
  end
end
