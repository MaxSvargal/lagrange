defmodule Gatehouse.HeavyRouteTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1347, a heavy run starts on the seat that finishes it first
  # protects: coding-loop/FR-968, a routed green precommit is recorded for the tree it proved

  import Gatehouse.HeavyQueueFixture
  import Gatehouse.HeavySeatsFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  defp greens(kind, seconds), do: for(_ <- 1..5, do: {kind, seconds, 0})

  # A held local run of `kind`, `elapsed` seconds in: a fixture run holding the seat, its ticket rewritten.
  defp held(local, kind, elapsed) do
    id = enqueue(local, "H")
    socket = assert_started("H")
    ticket = ticket(local, id)
    admitted = System.os_time(:microsecond) - elapsed * 1_000_000
    command = if kind == "prepush", do: ["mix", "prepush"], else: ticket["command"]
    ticket = Map.merge(ticket, %{"kind" => kind, "admitted" => admitted, "command" => command})
    File.write!(Path.join(local.queue, "#{id}.json"), JSON.encode!(ticket))
    socket
  end

  defp enqueue_mix(local, args) do
    {out, 0} = heavy(local, ["enqueue", "--" | ["mix" | args]])
    out |> String.split("\n", trim: true) |> List.last() |> String.trim()
  end

  defp seconds(line, name) do
    [_, seconds] = Regex.run(~r/#{name} (\d+) s/, line)
    String.to_integer(seconds)
  end

  describe "testing/FR-1347/S1" do
    @describetag scenario: "testing/FR-1347/S1"

    # testing/FR-1616 replaces the finish-time rule: the seat with room wins although slower.
    test "a seat with room wins although the local seat would finish first", %{tmp_dir: dir} do
      %{local: local, remote: remote} = two_seats(dir)
      history(local, greens("prepush", 790))
      history(remote, greens("prepush", 6660))
      holder = held(local, "prepush", 200)

      id = enqueue_mix(local, ["prepush"])
      {out, status} = heavy(local, ["wait", id])

      assert status == 0, out
      assert ticket(local, id)["seat"] == "dev1"
      log = log(local, id)
      assert seconds(log, "local mac") in 1300..1382, log
      assert log =~ "dev1 6660 s + transport unmeasured", log
      assert log =~ "-> dev1", log
      refute_started(500)
      release(holder)
    end
  end

  describe "testing/FR-1347/S2" do
    @describetag scenario: "testing/FR-1347/S2"

    test "the remote seat wins when it finishes first", %{tmp_dir: dir} do
      %{local: local, remote: remote} = two_seats(dir)
      history(local, greens("prepush", 790) ++ greens("transport", 40))
      history(remote, greens("prepush", 1500))

      # 90 s left of the held run: the three queued ahead make the local finish 3250 s, without them 880 s.
      holder = held(local, "prepush", 700)

      for ago <- [30, 20, 10],
          do: put_ticket(local, "queued", "prepush", ago, %{"route" => "local"})

      File.write!(Path.join(dir, "remote-exit"), "3\n")

      id = enqueue_mix(local, ["prepush"])
      {out, status} = heavy(local, ["wait", id])

      assert status == 3, out
      assert out =~ "remote-out prepush", out
      assert ticket(local, id)["seat"] == "dev1"
      log = log(local, id)
      assert seconds(log, "local mac") in 3235..3250, log
      assert log =~ "dev1 1500 s + transport 40 s = 1540 s", log
      assert log =~ "-> dev1", log
      refute_started(500)
      release(holder)
    end
  end

  describe "testing/FR-1347/S3" do
    @describetag scenario: "testing/FR-1347/S3"

    test "an unanswering seat is skipped", %{tmp_dir: dir} do
      %{local: local, remote: remote} = two_seats(dir, report_ms: 3000)
      history(local, greens("prepush", 790))
      history(remote, greens("prepush", 100))
      File.write!(Path.join(dir, "slow"), "")

      id = enqueue_mix(local, ["prepush"])
      release(assert_started("mix prepush"))
      assert {_, 0} = heavy(local, ["wait", id])

      log = log(local, id)
      assert log =~ "dev1 not answering (does not answer within 3 s)", log
      assert log =~ "-> local", log
    end
  end

  describe "testing/FR-1347/S4" do
    @describetag scenario: "testing/FR-1347/S4"

    test "no history still goes to the seat with room", %{tmp_dir: dir} do
      %{local: local} = two_seats(dir)

      id = enqueue_mix(local, ["gatehouse.step", "sobelow", "--all"])
      assert {_, 0} = heavy(local, ["wait", id])

      log = log(local, id)
      assert log =~ "route step:sobelow: local mac unknown", log
      assert log =~ "dev1 unknown + transport unmeasured", log
      assert log =~ "-> dev1", log
      refute_started(500)
    end
  end

  describe "testing/FR-1347 decisions" do
    @describetag scenario: "testing/FR-1347/S2"

    alias Gatehouse.HeavyRun.Route

    defp report(seat, opts) do
      %{
        "seat" => seat,
        "load" => opts[:load] || 1.0,
        "ceiling" => opts[:ceiling] || 21.0,
        "heavy_seats" => opts[:seats] || 1,
        "held" => opts[:held] || [],
        "queued" => opts[:queued] || [],
        "durations" => %{
          "prepush" => %{"seconds" => opts[:prepush], "samples" => 5, "source" => "history"}
        },
        "transport" => opts[:transport]
      }
    end

    @tag scenario: "testing/FR-1488/S1"
    test "a tie goes to the remote seat, and an overloaded seat loses to one under its ceiling" do
      dev1 = %{name: "dev1"}
      local = report("mac", prepush: 1000, transport: 0)

      assert {{:remote, ^dev1}, tie} =
               Route.decide("prepush", local, [], [{dev1, {:ok, report("dev1", prepush: 1000)}}])

      assert String.ends_with?(tie, "-> dev1"), tie

      loaded = report("mac", prepush: 100, load: 50.0)

      assert {{:remote, ^dev1}, line} =
               Route.decide("prepush", loaded, [], [{dev1, {:ok, report("dev1", prepush: 9000)}}])

      assert line =~ "load 50/21", line
    end

    @tag scenario: "testing/FR-1488/S2"
    test "with no known duration on any seat the seat with room wins" do
      dev1 = %{name: "dev1"}
      local = report("mac", transport: 0)

      assert {{:remote, ^dev1}, line} =
               Route.decide("prepush", local, [], [{dev1, {:ok, report("dev1", [])}}])

      assert String.ends_with?(line, "-> dev1"), line
    end

    @tag scenario: "testing/FR-1616/S1"
    test "a seat with room is chosen even when the local estimate is faster" do
      dev1 = %{name: "dev1"}
      local = report("mac", prepush: 100, transport: 0)

      assert {{:remote, ^dev1}, line} =
               Route.decide("prepush", local, [], [{dev1, {:ok, report("dev1", prepush: 9000)}}])

      assert line =~ "local mac 100 s", line
      assert String.ends_with?(line, "-> dev1"), line
    end

    @tag scenario: "testing/FR-1616/S2"
    test "every seat full, over its ceiling, its heavy seats held or silent, overflows here" do
      dev1 = %{name: "dev1"}
      check = %{name: "check"}
      local = report("mac", prepush: 9000, transport: 0)
      held = [%{"kind" => "prepush", "elapsed" => 10}]

      assert {:local, line} =
               Route.decide("prepush", local, [], [
                 {dev1, {:ok, report("dev1", prepush: 100, load: 30.0)}},
                 {check, {:ok, report("check", prepush: 100, held: held)}}
               ])

      assert String.ends_with?(line, "-> local (overflow: no seat has room)"), line

      assert {:local, silent} =
               Route.decide("prepush", local, [], [
                 {dev1, {:error, "does not answer within 20 s"}}
               ])

      assert silent =~ "dev1 not answering", silent
      assert String.ends_with?(silent, "(overflow: no seat has room)"), silent

      assert {{:remote, ^check}, _line} =
               Route.decide("mix precommit", local, [], [
                 {check, {:ok, report("check", prepush: 100, held: held)}}
               ])
    end

    test "queued runs are placed onto the earliest free heavy seat" do
      held = [%{"kind" => "prepush", "elapsed" => 100}]
      report = report("mac", prepush: 790, seats: 2, held: held)

      # Seat one frees at 690, seat two is free: the first queued run takes seat two (790), the second seat one (690 + 790).
      assert Route.finish(report, "prepush", ["prepush", "prepush"], 0) == 790 + 790
    end
  end

  describe "testing/FR-1445/S1" do
    @describetag scenario: "testing/FR-1445/S1"

    alias Gatehouse.HeavyRun.Route

    defp seat(name, cpus, load, held) do
      %{
        "seat" => name,
        "cpus" => cpus,
        "load" => load,
        "ceiling" => 40.0,
        "heavy_seats" => 2,
        "held" => for(_ <- 1..held//1, do: %{"kind" => "precommit", "elapsed" => 0}),
        "queued" => [],
        "durations" => %{
          "precommit" => %{"seconds" => 300, "samples" => 5, "source" => "history"}
        },
        "transport" => 0
      }
    end

    test "an idle check host beats a busy loop host listed first" do
      dev1 = %{name: "dev1"}
      check = %{name: "check"}

      assert {{:remote, ^check}, _} =
               Route.decide("precommit", seat("mac", 10, 2.0, 2), [], [
                 {dev1, {:ok, seat("dev1", 16, 12.0, 0)}},
                 {check, {:ok, seat("check", 32, 1.0, 0)}}
               ])

      assert {{:remote, ^dev1}, _} =
               Route.decide("precommit", seat("mac", 10, 2.0, 2), [], [
                 {dev1, {:ok, seat("dev1", 16, 12.0, 0)}},
                 {check, {:ok, seat("check", 32, 1.0, 2)}}
               ])
    end
  end

  describe "testing/FR-1438/S1" do
    @describetag scenario: "testing/FR-1438/S1"

    test "a busy local seat sends the run to a seat with no durations" do
      local = %{
        "seat" => "dev1",
        "load" => 1.0,
        "ceiling" => 16,
        "heavy_seats" => 1,
        "held" => [],
        "queued" => [],
        "durations" => %{"mix precommit" => %{"seconds" => 600}}
      }

      fresh = %{
        "seat" => "check",
        "load" => 0.0,
        "ceiling" => 32,
        "heavy_seats" => 4,
        "held" => [],
        "queued" => [],
        "durations" => %{}
      }

      seat = %{name: "check", host: "gate@check", repo: "lagrange", remote: "server"}
      ahead = ["mix precommit", "mix precommit"]

      assert {{:remote, ^seat}, line} =
               Gatehouse.HeavyRun.Route.decide("mix precommit", local, ahead, [
                 {seat, {:ok, fresh}}
               ])

      assert line =~ "check 600 s", line
    end
  end

  describe "coding-loop/FR-772" do
    alias Gatehouse.HeavyRun.Route
    alias Gatehouse.HeavyRun.Seat

    defp precommit_seat(name, cpus, load, durations) do
      %{
        "seat" => name,
        "cpus" => cpus,
        "load" => load,
        "ceiling" => cpus * 1.5,
        "heavy_seats" => 2,
        "held" => [],
        "queued" => [],
        "durations" => durations,
        "transport" => 3
      }
    end

    @tag scenario: "coding-loop/FR-772/S1"
    test "the check host's own step:precommit rows are its mix precommit figure", %{tmp_dir: dir} do
      state = Path.join(dir, "state")
      File.mkdir_p!(Path.join(state, "gatehouse"))

      File.write!(
        Path.join(state, "gatehouse/seat-history.tsv"),
        for(_ <- 1..5, do: "step:precommit\t400\t0\t\t0\t#{Seat.project(dir)}\n")
      )

      Gatehouse.Config.put_scoped(:env, %{"XDG_STATE_HOME" => state})
      Gatehouse.Config.put_scoped(:loadavg, 4.0)
      remote = Seat.report(dir, ceiling: 48.0)
      assert remote["durations"]["mix precommit"]["seconds"] == 400

      local =
        precommit_seat("dev1", 16, 20.0, %{
          "mix precommit" => %{"seconds" => 3560, "samples" => 5, "source" => "history"}
        })

      check = %{name: "check-178"}

      assert {{:remote, ^check}, line} =
               Route.decide("mix precommit", local, [], [{check, {:ok, remote}}])

      assert line =~ "check-178 400 s + transport 3 s = 403 s", line
      refute line =~ "(borrowed)", line
    end

    @tag scenario: "coding-loop/FR-772/S2"
    test "a borrowed tie goes to the seat with the lower load per core" do
      local =
        precommit_seat("dev1", 16, 19.2, %{
          "mix precommit" => %{"seconds" => 1193, "samples" => 5, "source" => "history"}
        })

      check = %{name: "check-178"}
      fresh = precommit_seat("check-178", 32, 12.8, %{})

      assert {{:remote, ^check}, line} =
               Route.decide("mix precommit", local, [], [{check, {:ok, fresh}}])

      assert line =~ ~r/check-178 [^;]*1193 s median of 5 history \(borrowed\)/, line
      refute line =~ ~r/local dev1 [^;]*\(borrowed\)/, line
      assert String.ends_with?(line, "-> check-178"), line

      busy = precommit_seat("check-178", 32, 60.0, %{})

      assert {:local, _line} = Route.decide("mix precommit", local, [], [{check, {:ok, busy}}])
    end
  end

  # A seat's `ssh` on `PATH`: drains the bundle, prints STUB_REPLY, exits STUB_EXIT.
  @ssh_stub ~S"""
  #!/bin/sh
  cat > /dev/null
  cat "$STUB_REPLY"
  exit "$(cat "$STUB_EXIT" 2>/dev/null || echo 0)"
  """

  defp lane_git(args, cd) do
    {out, 0} =
      System.cmd("git", args,
        cd: cd,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  defp routed_lane(dir) do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    bin = Path.join(dir, "bin")
    lane_git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    lane_git(~w(init -q --initial-branch=main #{lane}), dir)

    File.write!(Path.join(lane, ".gatehouse.exs"), """
    [handback: [host: "gate@check", path: "/home/gate/demo", remote: "server"]]
    """)

    File.write!(Path.join(lane, ".gitignore"), "_build/\n")
    lane_git(~w(add .gatehouse.exs .gitignore), lane)
    lane_git(~w(commit -q -m base), lane)
    lane_git(["remote", "add", "server", mirror], lane)
    lane_git(~w(push -q server main), lane)
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    lane_git(~w(add edit.txt), lane)
    lane_git(~w(commit -q -m edit), lane)

    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @ssh_stub)
    File.chmod!(Path.join(bin, "ssh"), 0o755)

    Gatehouse.Config.put_scoped(:root, lane)

    Gatehouse.Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_REPLY" => Path.join(dir, "reply"),
      "STUB_EXIT" => Path.join(dir, "exit")
    })

    [seat | _] = Gatehouse.HeavyRun.Remote.seats(lane)
    %{lane: lane, seat: seat, tree: lane_git(~w(rev-parse HEAD^{tree}), lane)}
  end

  defp seat_ends(dir, started_tree, ended_tree, status) do
    File.write!(Path.join(dir, "reply"), """
    lane-gate: seat 3 of demo runs tree #{started_tree} in lagrange-runs.slice as lagrange-lane-gate-demo-3
    precommit:
    lane-gate: run 20261126-0412-7 of demo, gate precommit, tree #{ended_tree}, exit #{status}
    """)

    File.write!(Path.join(dir, "exit"), "#{status}\n")
  end

  defp routed_precommit(seat, lane) do
    ExUnit.CaptureIO.capture_io(fn ->
      send(self(), {:routed, Gatehouse.HeavyRun.Remote.start(seat, lane, "precommit")})
    end)

    assert_received {:routed, result}
    result
  end

  describe "coding-loop/FR-968" do
    @tag scenario: "coding-loop/FR-968/S1"
    test "a green seat run records the tree", %{tmp_dir: dir} do
      %{lane: lane, seat: seat, tree: tree} = routed_lane(dir)
      seat_ends(dir, tree, tree, 0)

      assert {:ran, 0} = routed_precommit(seat, lane)

      assert %{"status" => "ok", "seat" => "gate@check", "run" => "20261126-0412-7"} =
               Gatehouse.Verdicts.fetch(lane, tree, "precommit")
    end

    @tag scenario: "coding-loop/FR-968/S2"
    test "another tree records nothing", %{tmp_dir: dir} do
      %{lane: lane, seat: seat, tree: tree} = routed_lane(dir)
      seat_ends(dir, tree, String.duplicate("0", 40), 0)

      assert {:ran, 0} = routed_precommit(seat, lane)

      assert Gatehouse.Verdicts.fetch(lane, tree, "precommit") == nil
    end

    test "a seat that exits 75 records nothing", %{tmp_dir: dir} do
      %{lane: lane, seat: seat, tree: tree} = routed_lane(dir)
      seat_ends(dir, tree, tree, 75)

      routed_precommit(seat, lane)

      assert Gatehouse.Verdicts.fetch(lane, tree, "precommit") == nil
    end
  end
end
