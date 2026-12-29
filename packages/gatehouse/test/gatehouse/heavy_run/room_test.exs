defmodule Gatehouse.HeavyRun.RoomTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-9330 and testing/FR-9331, one admission decision on CPU pressure, idle
  # cores with steal busy, IO pressure and memory less the swap a pressed host pages, and a waiting room ranked by value

  alias Gatehouse.HeavyRun.Room

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @quiet %{
    cpu_some: 2.0,
    io_full: 0.5,
    idle: 0.6,
    avail_mb: 40_000,
    swap_mb: 100,
    mem_some: 0.57
  }

  # The 178 reading of 2026-12-19: 64 vCPUs, steal 21.8% and IO wait 8% of 2 s busy.
  @stat_before "cpu  212541680 61722622 84146913 775032816 89583050 0 4099002 142403848 0 0\n"
  @stat_later "cpu  212543640 61726183 84148442 775035014 89584116 0 4099051 142406740 0 0\n"

  setup %{tmp_dir: dir} do
    Gatehouse.Config.put_scoped(:room, dir)
    :ok
  end

  describe "testing/FR-9330/S1" do
    @describetag scenario: "testing/FR-9330/S1"

    test "each pressed resource holds a start and names itself" do
      assert Room.held("turn", @quiet, 64) == nil

      assert Room.held("gate", %{@quiet | cpu_some: 32.45}, 64) =~
               "cpu pressure 32.45 at or over 20.0 (some avg60)"

      assert Room.held("heavy", %{@quiet | cpu_some: 32.45}, 64) =~ "cpu pressure 32.45"

      assert Room.held("gate", %{@quiet | io_full: 11.76}, 64) =~
               "io pressure 11.76 at or over 10.0 (full avg60)"

      # A turn writes no build; IO pressure from seat runs never holds it.
      assert Room.held("turn", %{@quiet | io_full: 44.03}, 64) == nil
      assert Room.held("heavy", %{@quiet | io_full: 44.03}, 64) =~ "io pressure 44.03"
      assert Room.held("lane", %{@quiet | io_full: 25.34}, 64) == nil
      assert Room.held("lane", %{@quiet | io_full: 44.03}, 64) =~ "at or over 35.0"
      assert Room.held("gate", %{@quiet | io_full: 25.34}, 64) =~ "at or over 10.0"

      assert Room.held("lane", %{@quiet | avail_mb: 9000, swap_mb: 6400, mem_some: 12.4}, 64) =~
               "9000 MB available less 6400 MB of swap in use at memory pressure 12.4"
    end

    test "stale swap holds no turn; the same swap on a thrashing host does", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "pressure"))
      Gatehouse.Config.put_scoped(:proc, dir)

      File.write!(Path.join(dir, "meminfo"), """
      MemAvailable:    7633920 kB
      SwapTotal:       8388604 kB
      SwapFree:              0 kB
      """)

      psi =
        &File.write!(Path.join(dir, "pressure/memory"), "some avg10=0.00 avg60=#{&1} total=1\n")

      psi.("0.57")
      assert Room.held("turn", Room.reading(), 64) == nil

      psi.("5.00")

      assert Room.held("turn", Room.reading(), 64) =~
               "7455 MB available less 8191 MB of swap in use at memory pressure 5.0"
    end

    test "memory short without swap holds a start and names no swap" do
      assert Room.held("turn", %{@quiet | avail_mb: 5000}, 64) ==
               "5000 MB available less the reserve 4096 MB, under the 1536 MB of a turn"
    end

    test "lane prep is held by the disk and memory only, never by CPU pressure or busy cores" do
      loaded = %{@quiet | cpu_some: 41.2, idle: 0.01}

      assert Room.held("lane", loaded, 64) == nil
      assert Room.held("gate", loaded, 64) =~ "cpu pressure 41.2"
      assert Room.held("turn", %{loaded | cpu_some: 2.0}, 64) =~ "0.6 idle cores of 64"
      assert Room.held("lane", %{loaded | io_full: 36.0}, 64) =~ "at or over 35.0"
    end

    test "a turn starts under CPU pressure while a core is idle and waits without one" do
      # 178 on 2026-12-29: pressure 27.02, 22% of 64 cores idle.
      pressed = %{@quiet | cpu_some: 27.02, idle: 0.22}

      assert Room.held("turn", pressed, 64) == nil
      assert Room.held("gate", pressed, 64) =~ "cpu pressure 27.02"
      assert Room.held("turn", %{pressed | idle: 0.01}, 64) =~ "0.6 idle cores of 64"
      assert Room.held("turn", %{pressed | avail_mb: 5000}, 64) =~ "5000 MB available"
    end
  end

  describe "deployment/FR-9362/S3" do
    @describetag scenario: "deployment/FR-9362/S3"

    test "lane prep goes on at the seats' IO bound of a rotational disk and waits above its own" do
      seat_bound = 30.0

      assert Room.held("lane", %{@quiet | io_full: seat_bound}, 64) == nil
      assert Room.held("lane", %{@quiet | io_full: 34.99}, 64) == nil
      assert Room.held("lane", %{@quiet | io_full: 35.0}, 64) =~ "at or over 35.0"
      assert Room.held("turn", %{@quiet | io_full: 65.0}, 64) == nil
    end
  end

  describe "testing/FR-9330/S2" do
    @describetag scenario: "testing/FR-9330/S2"

    test "steal and IO wait count as busy cores" do
      idle = Room.idle_share(@stat_before, @stat_later)
      assert_in_delta idle, 2198 / 13_255, 0.0001

      assert Room.held("heavy", %{@quiet | idle: idle}, 32) =~
               "5.3 idle cores of 32, steal and IO wait busy, under the 8 of a heavy"

      assert Room.held("turn", %{@quiet | idle: idle}, 64) == nil
    end

    test "a missing reading holds nothing" do
      none = %{cpu_some: nil, io_full: nil, idle: nil, avail_mb: nil, swap_mb: nil, mem_some: nil}
      assert Room.held("heavy", none, 4) == nil
      assert Room.pressure(nil, "some") == nil
      assert Room.idle_share(nil, @stat_later) == nil
    end
  end

  defp waiter(dir, line),
    do: File.write!(Path.join(dir, "#{line}-1-#{System.pid()}"), "turn")

  describe "testing/FR-9331/S1" do
    @describetag scenario: "testing/FR-9331/S1"

    test "a better-ranked waiter goes first; a worse one does not hold", %{tmp_dir: dir} do
      waiter(dir, Room.rank_line({1, 0}))

      assert Room.check("turn", {2, 3}, reading: @quiet) =~ "behind 1-000000-"
      assert Room.check("turn", {0, 0}, reading: @quiet) == nil
      assert Room.check("turn", {1, 0}, reading: @quiet) == nil
    end

    test "a waiter whose process is gone holds nothing", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "0-000000-1-999999999"), "lane")

      assert Room.check("turn", {3, 0}, reading: @quiet) == nil
      assert File.ls!(dir) == []
    end
  end

  describe "testing/FR-9331/S2" do
    @describetag scenario: "testing/FR-9331/S2"

    test "a start waits until the better waiter left and the host has room", %{tmp_dir: dir} do
      waiter(dir, Room.rank_line({0, 0}))
      test = self()

      sleep = fn _ms ->
        send(test, :slept)
        File.rm_rf!(Path.join(dir, "0-*") |> Path.wildcard() |> hd())
      end

      notify = &send(test, {:waiting, &1})

      assert :ok = Room.wait("lane", {2, 5}, reading: @quiet, sleep: sleep, notify: notify)
      assert_received {:waiting, "behind 0-000000-" <> _}
      assert_received :slept
      assert File.ls!(dir) == []
    end

    test "a deferred or held change takes no place" do
      assert {:error, "a deferred or held change takes no place"} = Room.wait("lane", nil)
      assert Room.check("turn", nil) =~ "takes no place"
    end
  end
end
