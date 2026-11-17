defmodule Gatehouse.GateSlotPeakTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1310, a gate run records the peak memory of its process tree; testing/FR-1311, a gate slot
  # reserves the memory its gate was measured to use

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)
  @mib 1024 * 1024

  setup %{tmp_dir: dir} do
    first = Gatehouse.Ports.free_block(1)

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(first + 100)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_GATE_SLOT", nil},
      {"GATEHOUSE_GATE_SLOTS", "1"},
      {"GATEHOUSE_GATE_SLOT_GIB", nil},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_LOCAL_ONLY", "1"}
    ]

    {:ok, env: env, dir: dir}
  end

  defp script(context, body, env \\ []) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, ["-e", "Code.require_file(#{inspect(@source)})\n" <> body]},
        {:cd, context.dir},
        {:env, charlists(context.env ++ env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
  end

  defp holder(context, label, env \\ []) do
    script(
      context,
      """
      Gatehouse.GateSlot.hold(#{inspect(label)}, fn ->
        IO.puts("in")
        IO.gets("")
      end, gate: "precommit")
      """,
      env
    )
  end

  defp charlists(env) do
    Enum.map(env, fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp release(%{port: port}), do: Port.command(port, "\n")

  defp heard(%{port: port} = beam, text, timeout \\ 30_000) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text, timeout)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}")
    after
      timeout -> flunk("nothing said #{text}")
    end
  end

  defp exited(%{port: port}) do
    assert_receive {^port, {:exit_status, status}}, 60_000
    status
  end

  defp rows(dir) do
    case File.read(Path.join(dir, "gatehouse/gate-peaks")) do
      {:ok, text} -> for line <- String.split(text, "\n", trim: true), do: JSON.decode!(line)
      {:error, :enoent} -> []
    end
  end

  describe "testing/FR-1310/S1" do
    @tag subject: "testing/FR-1310/S1"
    test "testing/FR-1310/S1 a run records its tree, not its largest process", context do
      child =
        "held = :binary.copy(<<1>>, 600_000_000); receive do after 10_000 -> IO.puts(byte_size(held)) end"

      gate =
        script(context, """
        Gatehouse.GateSlot.hold("mix gatehouse.run precommit", fn ->
          own = :binary.copy(<<1>>, 400_000_000)
          children = for _ <- 1..2, do: Task.async(fn -> System.cmd("elixir", ["-e", #{inspect(child)}]) end)
          Task.await_many(children, 60_000)
          IO.puts("own \#{byte_size(own)}")
        end, gate: "precommit")
        """)

      assert exited(gate) == 0
      assert [%{"gate" => "precommit", "peak" => peak, "wall_s" => wall}] = rows(context.dir)
      assert peak >= 1_500 * @mib, "peak #{div(peak, @mib)} MiB"
      assert wall >= 10
    end
  end

  describe "testing/FR-1310/S2" do
    @tag subject: "testing/FR-1310/S2"
    test "testing/FR-1310/S2 a killed run leaves no row", context do
      killed = holder(context, "killed")
      heard(killed, "in")
      System.cmd("kill", ["-9", to_string(killed.pid)])
      assert exited(killed) != 0

      failed =
        script(
          context,
          ~s|Gatehouse.GateSlot.hold("failed", fn -> exit({:shutdown, 3}) end, gate: "precommit")|
        )

      assert exited(failed) == 3

      next = holder(context, "next")
      heard(next, "in")
      release(next)
      assert exited(next) == 0

      assert [%{"pid" => pid}] = rows(context.dir)
      assert pid == to_string(next.pid)
    end
  end
end
