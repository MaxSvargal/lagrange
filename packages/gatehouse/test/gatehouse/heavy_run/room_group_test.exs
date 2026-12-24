defmodule Gatehouse.HeavyRun.RoomGroupTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-9330, a start is admitted only while the slice its work runs in has the room it costs,
  # whatever the host's MemAvailable says and wherever the process that decides runs

  alias Gatehouse.HeavyRun.Room

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @manager "user.slice/user-1000.slice/user@1000.service"
  @runs "#{@manager}/lagrange.slice/lagrange-runs.slice"
  @watch "#{@manager}/app.slice/lagrange-loop-watch.service"

  setup %{tmp_dir: dir} do
    Gatehouse.Config.put_scoped(:room, Path.join(dir, "room"))
    Gatehouse.Config.put_scoped(:proc, Path.join(dir, "proc"))

    write!(dir, "proc/self/status", "Name:\tbeam.smp\nUid:\t1000\t1000\t1000\t1000\n")
    write!(dir, "proc/meminfo", "MemTotal: 129761280 kB\nMemAvailable: #{100 * 1024 * 1024} kB\n")
    write!(dir, "sys/fs/cgroup/#{@watch}/memory.current", "1000000\n")
    decider!(dir, @watch)
    :ok
  end

  defp decider!(dir, group), do: write!(dir, "proc/self/cgroup", "0::/#{group}\n")

  defp write!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp group!(dir, group, files) do
    for {file, mb} <- files,
        do: write!(dir, "sys/fs/cgroup/#{group}/#{file}", "#{mb * 1024 * 1024}\n")

    :ok
  end

  defp pressure!(dir, group, avg60),
    do:
      write!(
        dir,
        "sys/fs/cgroup/#{group}/memory.pressure",
        "some avg10=0.00 avg60=#{avg60} avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n"
      )

  # {who decides, memory.high, memory.current, held?}; the host has 100 GB available in every row
  @table [
    # 178 on 2026-12-24: the slice stood at its memory.high
    {@watch, 50_586, 50_688, true},
    {@watch, 50_586, 45_686, true},
    {@watch, 50_586, 30_000, false},
    {"#{@runs}/lagrange-loop-1.service", 50_586, 50_688, true},
    {"#{@runs}/lagrange-loop-1.service", 50_586, 30_000, false},
    {"user.slice/user-1000.slice/session-4.scope", 50_586, 50_688, true},
    {"system.slice/lagrange-trainq.service", 50_586, 50_688, true},
    # a small host's slice is under the reserve of a large one, and an empty one still takes a start
    {@watch, 6000, 100, false},
    {@watch, 2000, 0, false}
  ]

  test "the slice the work runs in decides, not the group of the one who asks", %{tmp_dir: dir} do
    for {decider, high, current, held?} = row <- @table do
      decider!(dir, decider)
      group!(dir, @runs, [{"memory.high", high}, {"memory.current", current}])
      reason = Room.held("turn", Room.reading("turn"), 64)

      assert reason != nil == held?, inspect({row, reason})

      if held?,
        do:
          assert(
            reason =~
              "lagrange-runs.slice has #{max(high - current, 0)} MB of its #{high} MB memory limit free"
          )

      assert Room.check("turn", {2, 0}) == reason
    end
  end

  test "a full group of the one who asks holds no turn of another slice", %{tmp_dir: dir} do
    group!(dir, "#{@manager}/app.slice", [{"memory.high", 8000}, {"memory.current", 8000}])
    group!(dir, @runs, [{"memory.high", 50_586}, {"memory.current", 20_000}])

    assert Room.held("turn", Room.reading("turn"), 64) == nil
    # lane prep runs where it is asked
    assert Room.held("lane", Room.reading("lane"), 64) =~
             "app.slice has 0 MB of its 8000 MB memory limit free"
  end

  test "the group's swap counts while the group itself pages", %{tmp_dir: dir} do
    group!(dir, @runs, [
      {"memory.high", 50_586},
      {"memory.current", 40_000},
      {"memory.swap.current", 7000}
    ])

    pressure!(dir, @runs, "0.57")
    assert Room.held("turn", Room.reading("turn"), 64) == nil

    pressure!(dir, @runs, "97.00")

    assert Room.held("turn", Room.reading("turn"), 64) =~
             "10586 MB of its 50586 MB memory limit free less 7000 MB of swap in use at memory pressure 97.0"
  end

  test "how many starts fit is what the group's free memory pays for", %{tmp_dir: dir} do
    assert Room.fits("turn", Room.group("turn")) == nil

    group!(dir, @runs, [{"memory.high", 50_586}, {"memory.current", 50_586}])
    assert Room.fits("turn", Room.group("turn")) == 0

    group!(dir, @runs, [{"memory.current", 50_586 - 4096 - 2 * 1536}])
    assert Room.fits("turn", Room.group("turn")) == 2
  end
end
