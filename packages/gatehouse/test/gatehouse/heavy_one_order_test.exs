defmodule Gatehouse.HeavyOneOrderTest do
  @moduledoc """
  `testing/FR-1449`: a gate run that waits for its seat through
  `Gatehouse.HeavyRun.hold/3` and a queued run of `Gatehouse.HeavyRun.Queue`
  wait in one order, the order they began to wait in. The queue is
  `Gatehouse.HeavyQueueFixture`'s; the gate run is a child VM that, holding
  its seat, sends `P` to the fixture's listener as a queued run sends its name.
  """
  # protects: testing/FR-1449, a gate run taking the seat before an older queued run, or the reverse
  use ExUnit.Case, async: true

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # The gate run: `hold/3` in a child VM, its seat announced as `P`.
  # `retry_ms`: how often it retries for its seat; a slow one loses any race.
  defp gate_run(context, retry_ms \\ 1_000) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
    Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)
    Gatehouse.HeavyRun.hold("mix prepush", fn ->
      {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, #{context.signal}, [:binary, active: false, packet: :line])
      :ok = :gen_tcp.send(socket, "P\\n")
      {:ok, _} = :gen_tcp.recv(socket, 0)
    end, sleep: fn _ -> Process.sleep(#{retry_ms}) end)
    """

    env = for {name, value} <- context.env, do: {to_charlist(name), value && to_charlist(value)}

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:args, code_path() ++ ["-e", script]},
        {:cd, context.dir},
        {:env, Enum.map(env, fn {name, value} -> {name, value || false} end)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> kill(pid) end)
    port
  end

  defp sixteen_cpus(context),
    do: %{
      context
      | env: List.keystore(context.env, "GATEHOUSE_SEAT_CPUS", 0, {"GATEHOUSE_SEAT_CPUS", "16"})
    }

  defp seat_port(context), do: context.env |> List.keyfind("GATEHOUSE_HEAVY_PORT", 0) |> elem(1)

  # Until the gate run took its place in the order.
  defp await_waiting(context, deadline \\ System.monotonic_time(:millisecond) + 120_000) do
    dir = Path.join(context.dir, "gatehouse/arrivals-#{seat_port(context)}")

    cond do
      match?({:ok, [_ | _]}, File.ls(dir)) ->
        :ok

      System.monotonic_time(:millisecond) > deadline ->
        flunk("the gate run never began to wait")

      true ->
        Process.sleep(100)
        await_waiting(context, deadline)
    end
  end

  describe "testing/FR-1449/S1" do
    @describetag scenario: "testing/FR-1449/S1"

    # A is kept back by the load (16 CPUs, ceiling 24), as the queue head on
    # dev1 was, so only the order can keep the gate run off the freed seat.
    test "a queued run waiting first takes the freed seat before a later gate run",
         %{tmp_dir: dir} do
      context = sixteen_cpus(queue(dir))
      holder = enqueue(context, "H")
      h = assert_started("H")
      load(context, 30)
      a = enqueue(context, "A")
      refute_started(3_000)
      assert ticket(context, a)["state"] == "queued"

      gate_run(context)
      await_waiting(context)

      release(h)
      assert {_output, 0} = heavy(context, ["wait", holder])
      refute_started(5_000)
      load(context, 0.5)
      release(assert_started("A"))
      release(assert_started("P"))
    end
  end

  describe "testing/FR-1449/S2" do
    @describetag scenario: "testing/FR-1449/S2"

    test "a gate run waiting first takes the freed seat before a later queued run",
         %{tmp_dir: dir} do
      context = queue(dir)
      holder = enqueue(context, "H")
      h = assert_started("H")

      # The gate run retries every 5 s, the queue every second.
      gate_run(context, 5_000)
      await_waiting(context)
      a = enqueue(context, "A")
      refute_started(3_000)

      release(h)
      assert {_output, 0} = heavy(context, ["wait", holder])
      release(assert_started("P"))
      release(assert_started("A"))
      assert {_output, 0} = heavy(context, ["wait", a])
    end
  end
end
