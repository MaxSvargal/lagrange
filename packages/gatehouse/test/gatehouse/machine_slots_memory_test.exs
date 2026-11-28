defmodule Gatehouse.MachineSlotsMemoryTest do
  @moduledoc """
  The machine's test lane slots are sized from free memory as well as the
  schedulers (`testing/FR-1602`): the smaller of the schedulers and the free
  memory less the reserve over a lane's cost, one at least, pinned by
  `GATEHOUSE_MACHINE_SLOTS`, sized once a run; a slot taker that reads free
  memory under the reserve waits while another slot is held; the pack's
  plan line names the bound that set its lane count.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1602, the machine's test lane slots fit its free memory,
  # so the memory bound of testing/FR-901 holds across the runs of one machine

  alias Gatehouse.{Config, HeavyRun}
  alias Gatehouse.Tests.{Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mb 1024 * 1024
  @gb 1024 * @mb

  # 178 on 2026-11-28: 64 schedulers, lagrange-runs.slice memory.high 43.7 GB,
  # a tenth of 62 GB kept, the 2 GB fallback a lane.
  @host %{cpus: 64, available: round(43.7 * @gb), reserve: round(6.2 * @gb), cost: 2 * @gb}

  # The env vars a lane on the check host carries stay out of the test.
  setup do
    Config.put_scoped(:machine_slots_env, :unset)
    Config.put_scoped(:machine_slot_env, :unset)
    :ok
  end

  # A reader of machine inputs whose figures the test moves.
  defp inputs!(inputs) do
    {:ok, agent} = Agent.start_link(fn -> inputs end)
    reader = fn -> Agent.get(agent, & &1) end
    Config.put_scoped(:machine_inputs, reader)
    agent
  end

  describe "the count" do
    @tag scenario: "testing/FR-1602/S1"
    test "free memory binds before the schedulers" do
      assert {18, why} = HeavyRun.machine_cap(@host)
      assert why =~ "mem-bound"
      assert why =~ "43.7 GB free - 6.2 GB reserve / 2.0 GB per lane"
    end

    @tag scenario: "testing/FR-1602/S1"
    test "the schedulers bind when memory is to spare" do
      assert {8, why} = HeavyRun.machine_cap(%{@host | cpus: 8})
      assert why =~ "cpu-bound: 8 schedulers"
    end

    @tag scenario: "testing/FR-1602/S1"
    test "one slot when the reserve takes all the free memory" do
      assert {1, why} = HeavyRun.machine_cap(%{@host | available: 4 * @gb})
      assert why =~ "mem-bound"
    end

    @tag scenario: "testing/FR-1602/S1"
    test "unread free memory leaves the schedulers" do
      assert {64, why} = HeavyRun.machine_cap(%{@host | available: nil})
      assert why =~ "cpu-bound: 64 schedulers, free memory not read"
    end

    @tag scenario: "testing/FR-1602/S2"
    test "the env var pins the count whatever memory says" do
      inputs!(%{@host | available: 4 * @gb})
      Config.put_scoped(:machine_slots_env, "44")

      assert HeavyRun.machine_cap() == {44, "pinned by GATEHOUSE_MACHINE_SLOTS"}
      assert HeavyRun.machine_slots() == 44
    end

    @tag scenario: "testing/FR-1602/S4"
    test "a run sizes its slots once, so its own lanes' memory does not shrink them" do
      agent = inputs!(@host)
      assert HeavyRun.machine_slots() == 18

      Agent.update(agent, &%{&1 | available: 20 * @gb})
      assert HeavyRun.machine_slots() == 18
    end
  end

  describe "the ports" do
    setup do
      port = Gatehouse.Ports.heavy_port()
      Config.put_scoped(:heavy_port, port)
      {:ok, port: port}
    end

    @tag scenario: "testing/FR-1602/S1"
    test "the slots are the first ports of a span the schedulers keep", %{port: port} do
      inputs!(%{@host | cpus: 8, available: 11 * @gb})

      assert HeavyRun.slot_ports() == [port + 2, port + 3]
      assert HeavyRun.slot_span() == 8
    end

    @tag scenario: "testing/FR-1602/S3"
    test "a taker under the reserve waits while another slot is held", %{port: port} do
      agent = inputs!(%{@host | cpus: 8, available: 30 * @gb})
      assert HeavyRun.machine_slots() == 8
      Agent.update(agent, &%{&1 | available: 5 * @gb})
      {:ok, held} = :gen_tcp.listen(port + 2, ip: {127, 0, 0, 1}, active: false)
      test = self()

      task = Task.async(fn -> HeavyRun.slot("lane b", fn _env -> send(test, :started) end) end)
      refute_receive :started, 1_000

      Agent.update(agent, &%{&1 | available: 30 * @gb})
      assert_receive :started, 2_000
      Task.await(task)
      :gen_tcp.close(held)
    end

    @tag scenario: "testing/FR-1602/S2"
    test "a pinned count does not wait under the reserve", %{port: port} do
      inputs!(%{@host | cpus: 8, available: 1 * @gb})
      Config.put_scoped(:machine_slots_env, "2")
      {:ok, held} = :gen_tcp.listen(port + 2, ip: {127, 0, 0, 1}, active: false)
      test = self()

      HeavyRun.slot("lane c", fn _env -> send(test, :started) end)
      assert_received :started
      :gen_tcp.close(held)
    end

    @tag scenario: "testing/FR-1602/S3"
    test "a taker under the reserve starts when no other slot is held" do
      inputs!(%{@host | cpus: 8, available: 1 * @gb})
      test = self()

      HeavyRun.slot("lane a", fn _env -> send(test, :started) end)
      assert_received :started
    end
  end

  describe "the plan line" do
    defmodule Table do
      @behaviour Gatehouse.Tests.Lanes.Table

      @impl true
      def base_lanes, do: [{"ops", "ops", [], []}]

      @impl true
      def split(_name), do: :partitioned

      @impl true
      def cases, do: 2
    end

    @tag scenario: "testing/FR-1602/S1"
    test "names the bound that set the lane count", %{tmp_dir: tmp} do
      dir = Path.join(tmp, "proj")
      File.mkdir_p!(Path.join(dir, "ops/test"))

      File.write!(Path.join(dir, ".gatehouse.exs"), """
      [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "slots-test-passes"]]
      """)

      File.write!(
        Path.join(dir, "ops/test/x_test.exs"),
        "defmodule T do\n  use ExUnit.Case\n  test \"t\" do\n    :ok\n  end\nend\n"
      )

      {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
      Store.record_duration(Store.default(dir), "ops/test/x_test.exs", :plain, 4_000)
      inputs!(@host)

      selection = %{
        tests: ["ops/test/x_test.exs"],
        machine_global: MapSet.new(),
        ranks: %{},
        run: nil
      }

      Lanes.affected_lanes(Table, dir, selection)

      lines = for {:mix_shell, :info, [line]} <- messages(), do: line

      assert Enum.any?(
               lines,
               &(&1 =~
                   "of wall time on 18 lanes (mem-bound: 43.7 GB free - 6.2 GB reserve / 2.0 GB per lane)")
             ),
             inspect(lines)
    end
  end

  defp messages do
    receive do
      message -> [message | messages()]
    after
      0 -> []
    end
  end
end
