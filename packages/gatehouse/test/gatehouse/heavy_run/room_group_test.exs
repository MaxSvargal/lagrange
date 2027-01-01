defmodule Gatehouse.HeavyRun.RoomGroupTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-9330, a start is admitted only while the slice its work runs in has the room it costs,
  # whatever the host's MemAvailable says and wherever the process that decides runs
  # protects: testing/FR-12282, the growth every admitted run of the slice still owes is no free memory, that of
  # idle turns as far as it can come at once beside the reserve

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

  @idle ~w(beam.smp erl_child_setup)
  @client @idle ++ ~w(bash sleep ssh tee)

  # {units of the slice with the anonymous MB each holds and its processes, MB still due, MB a turn is counted at}
  @growth [
    {[], 0, 1536},
    # one that just started owes the cost of a turn, a loop and an answer alike
    {[{"lagrange-loop-1", 100}], 1436, 1536},
    {[{"lagrange-answer-1", 100}], 1436, 1536},
    # it owes what the others hold when that is more
    {[{"lagrange-loop-1", 4000}, {"lagrange-answer-1", 4000}, {"lagrange-answer-2", 100}], 3900,
     4000},
    # 178 on 2026-12-30: one odd run of 15656 MB moves no other
    {[
       {"lagrange-answer-1", 15_656},
       {"lagrange-answer-2", 1826},
       {"lagrange-answer-3", 2001},
       {"lagrange-answer-4", 2261},
       {"lagrange-answer-5", 907},
       {"lagrange-loop-1", 1620}
     ], 175 + 1094 + 381, 2001},
    # a loop turn asks for room as it starts: of three that hold little one is charged, of four with one grown two
    {[{"lagrange-loop-1", 100}, {"lagrange-loop-2", 100}, {"lagrange-answer-1", 100}], 1436,
     1536},
    {[
       {"lagrange-loop-1", 2000},
       {"lagrange-loop-2", 100},
       {"lagrange-loop-3", 100},
       {"lagrange-loop-4", 100}
     ], 2 * 1436, 1536},
    # the rest is charged past the reserve: 1469 + 1436 + 1386 + 1306 + 1236 less 4096
    {[
       {"lagrange-loop-1", 67},
       {"lagrange-loop-2", 100},
       {"lagrange-loop-3", 150},
       {"lagrange-loop-4", 230},
       {"lagrange-answer-1", 300}
     ], 2737, 1536},
    # an ended unit owes nothing, a lane and a seat owe what the others of their kind hold
    {[{"lagrange-loop-1", 0}, {"lane-a", 42}, {"lane-b", 1211}, {"lane-c", 1607}], 1169, 1536},
    {[{"lagrange-lane-gate-demo-1", 300}, {"lagrange-lane-gate-demo-2", 3300}], 3000, 1536},
    {[{"orch-hub", 300}, {"other", 3300}], 0, 1536},
    # a loop that waits runs its VM and a poll; a VM alone, any other process, or none to read, is a turn
    {[{"lagrange-loop-1", 130, @client}, {"lagrange-answer-1", 148, @client ++ ["flock"]}], 0,
     1536},
    {[
       {"lagrange-loop-1", 67, @client},
       {"lagrange-loop-2", 100, @client ++ ["claude"]},
       {"lagrange-loop-3", 150, @client},
       {"lagrange-loop-4", 230, @client},
       {"lagrange-answer-1", 300, @client}
     ], 1436, 1536},
    {[{"lagrange-loop-1", 100, @client ++ ["beam.smp"]}], 1436, 1536},
    {[{"lagrange-loop-1", 100, @client ++ [nil]}], 1436, 1536},
    {[{"lagrange-loop-1", 100, @idle}], 1436, 1536},
    {[{"lagrange-loop-1", 100, @client -- ["sleep"]}], 1436, 1536},
    {[{"lane-a", 42, @client}, {"lane-b", 1211, []}, {"lane-c", 1607, []}], 1169, 1536}
  ]

  @tag scenario: ["testing/FR-12282/S1", "testing/FR-12282/S2", "testing/FR-12282/S3"]
  test "the growth still due is counted the same for a loop, an answer, a lane and a seat", %{
    tmp_dir: dir
  } do
    for {{units, due, turn}, n} <- Enum.with_index(@growth) do
      dir = Path.join(dir, "#{n}")
      Gatehouse.Config.put_scoped(:proc, Path.join(dir, "proc"))
      write!(dir, "proc/self/status", "Uid:\t1000\t1000\t1000\t1000\n")
      decider!(dir, @watch)

      # room for 2 turns beside what is due, then 1 MB less
      room = 4096 + due + 2 * turn

      for {room, fits} <- [{room, 2}, {room - 1, 1}] do
        group!(dir, @runs, [{"memory.high", 50_586}, {"memory.current", 50_586 - room}])

        for {unit, i} <- Enum.with_index(units) do
          at = "sys/fs/cgroup/#{@runs}/#{elem(unit, 0)}.service"
          write!(dir, "#{at}/memory.stat", "anon #{elem(unit, 1) * 1024 * 1024}\nfile 7\n")

          if tuple_size(unit) == 3 do
            names = unit |> elem(2) |> Enum.with_index(100 * (i + 1))
            write!(dir, "#{at}/cgroup.procs", Enum.map(names, &"#{elem(&1, 1)}\n"))
            for {name, pid} <- names, name, do: write!(dir, "proc/#{pid}/comm", "#{name}\n")
          end
        end

        group = Room.group("turn")

        assert {units, group.due_mb, group.turn_mb, Room.fits("turn", group)} ==
                 {units, due, turn, fits}

        assert Enum.sort(group.units) ==
                 units |> Enum.map(&{elem(&1, 0), elem(&1, 1)}) |> Enum.sort()
      end
    end
  end

  test "the refusal names what is still due", %{tmp_dir: dir} do
    group!(dir, @runs, [{"memory.high", 50_586}, {"memory.current", 43_519}])
    write!(dir, "sys/fs/cgroup/#{@runs}/lagrange-answer-1.service/memory.stat", "anon 1048576\n")

    assert Room.held("turn", Room.reading("turn"), 64) ==
             "lagrange-runs.slice has 7067 MB of its 50586 MB memory limit free less the reserve 4096 MB " <>
               "and 1535 MB still due to admitted runs, under the 1536 MB of a turn"
  end
end
