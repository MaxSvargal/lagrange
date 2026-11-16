defmodule Gatehouse.Tests.IdleAdmissionTest do
  @moduledoc """
  The slot pool reads the idle cores as their mean over the last
  `admission_window` samples and counts a lane in its settle window by the
  cores it used (`testing/FR-1305`, design D4). The sampler is fed a series
  of readings, so no reading of this machine paces it.
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1305: one quiet or busy second neither stalls nor floods the lane
  # queue, and a lane starting up idle counts the cores it uses, not a whole core

  alias Gatehouse.Tests.Lanes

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
  defp lane(pool, name) do
    me = self()

    pid =
      spawn_link(fn ->
        send(pool, {:take, self(), @gb, :sized})
        send(me, {:asked, self()})
        receive do: ({:slot, cases} -> send(me, {:started, name, cases}))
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

    settling = for n <- 1..3, do: lane(pool, n)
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
  # at each sample of its process tree.
  @tag scenario: "testing/FR-1305/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a lane's command reports the CPU time it used", %{tmp_dir: dir} do
    spin = ~S|end=$((SECONDS + 3)); while [ "$SECONDS" -lt "$end" ]; do :; done|
    lane = make_ref()

    assert {0, _peak, :ok} =
             Gatehouse.Tests.Watch.cmd(["bash", "-c", spin], cd: dir, usage: {self(), lane})

    reports = reports(lane)
    assert length(reports) >= 2
    assert Enum.max(reports) >= 500, inspect(reports)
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
end
