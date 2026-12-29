defmodule Gatehouse.Tests.LoadCeilingAdmissionTest do
  @moduledoc """
  The lane pool holds a further lane while the seat's five-minute load is
  at or above its ceiling, whatever its idle cores, memory or pinned lanes
  at once say, and always starts one lane when none runs. It only reads the
  ceiling (`testing/FR-1420`, design D3). The load comes from a file the
  `:loadavg` override names, lent to the pool, so no reading of this
  machine paces it.
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1420 - a full run's partitions never push the seat over its load ceiling

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Seat
  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A seat of 16 CPUs at 1.5 load per CPU: a ceiling of 24.
  setup %{tmp_dir: tmp} do
    loadavg = Path.join(tmp, "loadavg")
    Config.put_scoped(:root, tmp)
    Config.put_scoped(:loadavg, loadavg)

    Config.put_scoped(:env, %{
      "GATEHOUSE_SEAT_CPUS" => "16",
      "GATEHOUSE_LOAD_PER_CPU" => "1.5"
    })

    %{root: tmp, loadavg: loadavg}
  end

  defp pool(root, opts) do
    pid =
      Lanes.slot_pool(
        Keyword.merge(
          [
            free: fn -> nil end,
            reserve: 0,
            settle: 0,
            recheck: 20,
            clock: fn -> 0 end,
            load: Lanes.load_reader(root)
          ],
          opts
        )
      )

    Config.lend(pid)
    on_exit(fn -> Process.exit(pid, :kill) end)
    pid
  end

  defp lane(pool) do
    me = self()

    spawn_link(fn ->
      send(pool, {:take, self(), 1, :sized})
      receive do: ({:slot, _cases} -> send(me, {:admitted, self()}))
      receive do: (:never -> :ok)
    end)
  end

  defp pools do
    [
      pinned: [units: 4],
      live: [cap: 4, idle: fn -> 32 end, headroom: 2]
    ]
  end

  @tag scenario: "testing/FR-1420/S1"
  test "a second lane waits for the load to fall", %{root: root, loadavg: loadavg} do
    for {kind, opts} <- pools() do
      # The one-minute figure is under the ceiling; the five-minute one is over it.
      File.write!(loadavg, "20.0 25.0 22.0\n")
      pool = pool(root, opts)

      first = lane(pool)
      assert_receive {:admitted, ^first}, 5_000

      second = lane(pool)
      refute_receive {:admitted, ^second}, 300, "#{kind}: admitted over the ceiling"

      line = Lanes.progress_line(pool, [{"first", first}, {"second", second}], 5)
      assert line =~ "waiting: second"
      assert line =~ "load 25 over ceiling 24", "#{kind}: #{line}"

      File.write!(loadavg, "10.0 10.0 10.0\n")
      assert_receive {:admitted, ^second}, 5_000
      assert Seat.ceiling(root) == 24.0

      Process.unlink(first)
      Process.unlink(second)
      Process.exit(first, :kill)
      Process.exit(second, :kill)
    end
  end

  @tag scenario: "testing/FR-1420/S2"
  test "the first lane starts over the ceiling", %{root: root, loadavg: loadavg} do
    File.write!(loadavg, "40.0 40.0 40.0\n")

    for {kind, opts} <- pools() do
      pool = pool(root, opts)
      first = lane(pool)
      assert_receive {:admitted, ^first}, 5_000, "#{kind}: the first lane waited"
    end
  end

  defp clock do
    {:ok, clock} = Agent.start_link(fn -> 0 end)
    clock
  end

  defp at(clock, ms), do: Agent.update(clock, fn _ -> ms end)

  @tag scenario: "testing/FR-2076/S1"
  test "a lane held past the bound starts, the next waits again", %{root: root, loadavg: loadavg} do
    File.write!(loadavg, "25.0 25.0 25.0\n")
    clock = clock()

    pool =
      pool(root, units: 4, load_hold: 300_000, clock: fn -> Agent.get(clock, & &1) end)

    first = lane(pool)
    assert_receive {:admitted, ^first}, 5_000

    second = lane(pool)
    third = lane(pool)
    refute_receive {:admitted, _}, 200

    at(clock, 299_999)
    refute_receive {:admitted, _}, 200

    at(clock, 300_000)
    assert_receive {:admitted, ^second}, 5_000
    refute_receive {:admitted, ^third}, 200

    at(clock, 599_999)
    refute_receive {:admitted, ^third}, 200

    at(clock, 600_000)
    assert_receive {:admitted, ^third}, 5_000
  end

  # The steps of a gate share the pool, which the first of them starts.
  @tag scenario: "testing/FR-2076/S1"
  test "a held lane starts after the step that started the pool ended" do
    clock = clock()
    {:ok, output} = StringIO.open("")
    test = self()

    {step, step_ref} =
      spawn_monitor(fn ->
        Process.group_leader(self(), output)

        pool =
          Lanes.slot_pool(
            units: 4,
            free: fn -> nil end,
            reserve: 0,
            recheck: 20,
            load_hold: 300_000,
            clock: fn -> Agent.get(clock, & &1) end,
            load: fn -> "load 25 over ceiling 24" end
          )

        send(test, {:pool, pool})
      end)

    assert_receive {:pool, pool}, 5_000
    on_exit(fn -> Process.exit(pool, :kill) end)
    assert_receive {:DOWN, ^step_ref, :process, ^step, _}, 5_000
    StringIO.close(output)

    first = lane(pool)
    assert_receive {:admitted, ^first}, 5_000
    second = lane(pool)
    refute_receive {:admitted, ^second}, 200

    at(clock, 300_000)
    assert_receive {:admitted, ^second}, 5_000
    assert Process.alive?(pool)
  end

  @tag scenario: "testing/FR-2076/S2"
  test "a fall under the ceiling restarts the count", %{root: root, loadavg: loadavg} do
    File.write!(loadavg, "25.0 25.0 25.0\n")
    clock = clock()

    pool =
      pool(root, units: 4, load_hold: 300_000, clock: fn -> Agent.get(clock, & &1) end)

    first = lane(pool)
    assert_receive {:admitted, ^first}, 5_000

    second = lane(pool)
    refute_receive {:admitted, ^second}, 200

    at(clock, 200_000)
    refute_receive {:admitted, ^second}, 200

    File.write!(loadavg, "10.0 10.0 10.0\n")
    assert_receive {:admitted, ^second}, 5_000

    File.write!(loadavg, "25.0 25.0 25.0\n")
    third = lane(pool)
    refute_receive {:admitted, ^third}, 200

    at(clock, 400_000)
    refute_receive {:admitted, ^third}, 200

    at(clock, 499_999)
    refute_receive {:admitted, ^third}, 200

    at(clock, 500_000)
    assert_receive {:admitted, ^third}, 5_000
  end

  test "an unreadable load holds nothing", %{root: root, loadavg: loadavg} do
    File.write!(loadavg, "")
    pool = pool(root, units: 4)
    lanes = for _ <- 1..3, do: lane(pool)
    for lane <- lanes, do: assert_receive({:admitted, ^lane}, 5_000)
  end

  test "the pool sets no ceiling, load per CPU or seat count" do
    source = File.read!("lib/gatehouse/tests/lanes.ex")
    [_, pool] = String.split(source, "def slot_pool(opts) do", parts: 2)
    [pool | _] = String.split(pool, "  @doc false\n  def budget(table)", parts: 2)

    refute pool =~ "put_env"
    refute pool =~ "Config.put"
    refute pool =~ "put_override"
  end

  # The invariant: a quota on this run's own cores never lowers the bound the
  # machine's load is held against.
  @tag scenario: "testing/FR-1420/S1"
  test "a CPU quota sizes the run, not the ceiling of the machine's load", %{root: root} do
    Config.put_scoped(:env, %{"GATEHOUSE_LOAD_PER_CPU" => "1.5"})
    machine = Seat.load_cpus()
    ceiling = Seat.ceiling(root)
    assert Seat.cpus() <= machine

    Config.put_scoped(:cpu_max, "100000 100000\n")

    assert Seat.cpus() == 1
    assert Seat.load_cpus() == machine
    assert Seat.ceiling(root) == ceiling
    assert ceiling == machine * 1.5
  end
end
