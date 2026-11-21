defmodule Gatehouse.GateSlotPeakTest do
  # Sync: node_global -- FR-1310/S1 reads its tree's resident peak, which async neighbours lower (1337 of 1500 MiB beside gate_slot_test); verification/FR-905/S4 suspends the node's one heap monitor.
  use ExUnit.Case, async: false

  # protects: testing/FR-1310, a gate run records the peak memory of its process tree; testing/FR-1311, a gate slot
  # reserves the memory its gate was measured to use

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)
  @mib 1024 * 1024
  @gib 1024 * @mib

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.heavy_port()

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_GATE_SLOT", nil},
      {"GATEHOUSE_GATE_SLOTS", "1"},
      {"GATEHOUSE_GATE_SLOT_GIB", nil},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_LOCAL_ONLY", "1"},
      # A load the test sets (`testing/FR-1348`): 0.5 under any ceiling.
      {"GATEHOUSE_LOADAVG", Path.join(dir, "loadavg")},
      {"GATEHOUSE_SEAT_CPUS", "14"},
      {"GATEHOUSE_LOAD_PER_CPU", nil}
    ]

    File.write!(Path.join(dir, "loadavg"), "0.5 0.5 0.5\n")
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

  defp write_rows(dir, rows) do
    path = Path.join(dir, "gatehouse/gate-peaks")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Enum.map_join(rows, &(JSON.encode!(&1) <> "\n")))
  end

  defp peaks(gate, gibs), do: for(gib <- gibs, do: %{"gate" => gate, "peak" => round(gib * @gib)})

  # The reservation for `gate` over `rows` and the pool size it gives, as
  # `{reservation, count}` of `inspect`ed values.
  defp sized(context, gate, rows, gib_setting, cores, free, count_setting) do
    beam =
      script(context, """
      {gib, _source} = reservation = Gatehouse.GateSlot.reservation(#{inspect(gate)}, #{inspect(rows)}, #{inspect(gib_setting)})
      IO.puts("sized \#{inspect(reservation)} \#{Gatehouse.GateSlot.count(#{cores}, #{free}, #{inspect(count_setting)}, gib)}")
      """)

    [_, reservation, count] = Regex.run(~r/^sized (\{.*\}) (\d+)$/, heard(beam, "sized "))
    {reservation, String.to_integer(count)}
  end

  describe "testing/FR-1310/S1" do
    @tag subject: "testing/FR-1310/S1"
    test "testing/FR-1310/S1 a run records its tree, not its largest process", context do
      # By order, not by each child's own clock: a child holds its bytes and
      # says so, then waits for its stdin to close, and the gate keeps both
      # for 10 s from the moment both hold, so a slow boot of one child does
      # not leave the two windows apart. The bytes are random and each holder
      # reads one byte of every page twice a second, so a loaded host's
      # memory compressor or pager does not shrink what `ps` reads.
      child = ~S"""
      held = :crypto.strong_rand_bytes(600_000_000)
      IO.puts("held")
      me = self()
      spawn(fn -> IO.read(:eof); send(me, :eof) end)
      touch = fn touch ->
        for i <- 0..(byte_size(held) - 1)//4096, reduce: 0, do: (sum -> sum + :binary.at(held, i))
        receive do :eof -> :ok after 500 -> touch.(touch) end
      end
      touch.(touch)
      """

      gate =
        script(context, """
        Gatehouse.GateSlot.hold("mix gatehouse.run precommit", fn ->
          own = :crypto.strong_rand_bytes(400_000_000)
          elixir = System.find_executable("elixir")

          children =
            for _ <- 1..2,
              do: Port.open({:spawn_executable, elixir}, [:binary, {:line, 64}, args: ["-e", #{inspect(child)}]])

          for port <- children, do: (receive do {^port, {:data, {:eol, "held"}}} -> :ok end)
          until = System.monotonic_time(:millisecond) + 10_000

          touch = fn touch ->
            for i <- 0..(byte_size(own) - 1)//4096, reduce: 0, do: (sum -> sum + :binary.at(own, i))
            if System.monotonic_time(:millisecond) < until, do: (Process.sleep(500); touch.(touch))
          end

          touch.(touch)
          Enum.each(children, &Port.close/1)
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

  describe "testing/FR-1311/S1" do
    @tag subject: "testing/FR-1311/S1"
    test "testing/FR-1311/S1 a measured gate fits three slots", context do
      rows = peaks("precommit", [1.5, 1.7, 1.8, 1.9, 2.0])
      assert sized(context, "precommit", rows, nil, 14, 9 * @gib, nil) == {"{3, :measured}", 3}

      cold = peaks("precommit", [1.8, 1.8, 4.0, 1.8, 1.8])
      assert sized(context, "precommit", cold, nil, 14, 9 * @gib, nil) == {"{3, :measured}", 3}

      older = peaks("precommit", [9.0, 9.0, 9.0]) ++ rows
      assert sized(context, "precommit", older, nil, 14, 9 * @gib, nil) == {"{3, :measured}", 3}
    end
  end

  describe "testing/FR-1311/S2" do
    @tag subject: "testing/FR-1311/S2"
    test "testing/FR-1311/S2 too few rows keep the default", context do
      rows = peaks("precommit", [1.8, 1.8])
      assert sized(context, "precommit", rows, nil, 14, 9 * @gib, nil) == {"{6, :default}", 1}

      three = peaks("precommit", [1.8, 1.8, 1.8])
      assert sized(context, "precommit", three, nil, 14, 9 * @gib, nil) == {"{3, :measured}", 3}

      write_rows(context.dir, rows)
      first = holder(context, "first")
      heard(first, "in")
      waiter = holder(context, "second")
      assert heard(waiter, "waits") =~ "6 GiB a slot (default)"
      release(first)
      heard(waiter, "in")
      release(waiter)
    end
  end

  describe "testing/FR-1311/S3" do
    @tag subject: "testing/FR-1311/S3"
    test "testing/FR-1311/S3 a heavier gate gets bigger slots", context do
      rows =
        peaks("precommit", [1.5, 1.7, 1.8, 1.9, 2.0]) ++
          peaks("prepush", [3.5, 3.8, 4.0, 4.2, 4.5])

      assert sized(context, "prepush", rows, nil, 14, 9 * @gib, nil) == {"{6, :measured}", 1}
      assert sized(context, "precommit", rows, nil, 14, 9 * @gib, nil) == {"{3, :measured}", 3}
    end
  end

  describe "testing/FR-1311/S4" do
    @tag subject: "testing/FR-1311/S4"
    test "testing/FR-1311/S4 the settings win", context do
      rows = peaks("precommit", [1.5, 1.7, 1.8, 1.9, 2.0])
      assert sized(context, "precommit", rows, "4", 14, 9 * @gib, nil) == {"{4, :set}", 2}
      assert sized(context, "precommit", rows, "4", 14, 9 * @gib, "2") == {"{4, :set}", 2}
      assert sized(context, "precommit", rows, "4", 14, 1 * @gib, "2") == {"{4, :set}", 2}

      write_rows(context.dir, rows)
      env = [{"GATEHOUSE_GATE_SLOT_GIB", "4"}]
      first = holder(context, "first", env)
      heard(first, "in")
      waiter = holder(context, "second", env)
      assert heard(waiter, "waits") =~ "4 GiB a slot (set)"
      release(first)
      heard(waiter, "in")
      release(waiter)
    end
  end

  @tag scenario: "verification/FR-905/S4"
  test "a run whose heap monitor does not answer keeps its value and reports the floor" do
    assert Gatehouse.Capped.measure() == :heap
    heaps = Process.whereis(Gatehouse.Capped.Heaps)
    :sys.suspend(heaps)

    try do
      assert {:ok, :done, peak} =
               Gatehouse.Capped.run(fn -> :done end, Gatehouse.Capped.cap(:step),
                 sample: true,
                 heaps_timeout: 50
               )

      assert peak == Gatehouse.Capped.Heaps.floor_bytes()
    after
      :sys.resume(heaps)
    end
  end
end
