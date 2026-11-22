defmodule Gatehouse.HeavyHoldBoundTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1416, a holder of a heavy seat ends itself past
  # hold_max_minutes or after hang_minutes of silence: it stops its command,
  # frees the seat, exits 124 and leaves a heavy_end event; a talking holder
  # under the bound holds on
  # protects: testing/FR-1477, a holder whose only output is its own wait
  # notes ends as hung naming the last one; one printing its own work holds on
  # guards: no holder's `sh` outlives its test, in a session of its own

  import Gatehouse.HeavyQueueFixture, only: [queue: 1, kill: 1, alive?: 1]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Code.ensure_loaded!(Gatehouse.HeavyRun)
  """

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # A holder in its own OS process: it takes the seat through `hold/3` and
  # runs `command` in `sh`, its output passed through the holder.
  #
  # A port's program starts in a session of its own, so the holder's `sh`
  # outlives a kill of the holder. The `sh` writes its pid, which is its
  # process group, and the exit kills that group too.
  defp holder(context, label, command) do
    pids = Path.join(context.dir, "holder-#{System.unique_integer([:positive])}.pid")
    on_exit(fn -> kill_group(pids) end)

    beam_holder(context, label, """
    System.cmd("sh", ["-c", #{inspect("echo $$ > '#{pids}'; " <> command)}],
      into: IO.stream(),
      stderr_to_stdout: true
    )
    """)
  end

  # A holder whose run is `body`, Elixir code in the holder's own VM.
  defp beam_holder(context, label, body) do
    script = """
    Gatehouse.HeavyRun.hold(#{inspect(label)}, fn ->
      IO.puts("in")
      #{body}
    end)
    """

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", @prelude <> script]},
        {:cd, context.dir},
        {:env, charlists(context.env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> kill(pid) end)
    %{port: port, pid: pid}
  end

  defp kill_group(pidfile) do
    with {:ok, pid} <- File.read(pidfile), do: Gatehouse.Signal.group(String.trim(pid), "KILL")
  end

  defp charlists(env) do
    Enum.map(env, fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp heard(%{port: port} = beam, text) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}")
    after
      120_000 -> flunk("nothing said #{text}")
    end
  end

  # The lines up to the exit, and the exit status.
  defp ended(%{port: port} = beam, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} -> ended(beam, [line | lines])
      {^port, {:exit_status, status}} -> {Enum.reverse(lines), status}
    after
      120_000 -> flunk("the holder did not end")
    end
  end

  defp bound(context, settings) do
    File.write!(
      Path.join(context.dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 0, #{settings}]]\n"
    )
  end

  defp seat_port(context),
    do: context.env |> List.keyfind("GATEHOUSE_HEAVY_PORT", 0) |> elem(1) |> String.to_integer()

  defp free?(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        true

      {:error, :eaddrinuse} ->
        false
    end
  end

  defp heavy_ends(dir) do
    for line <-
          dir
          |> Path.join(".git/gatehouse/events.jsonl")
          |> File.read!()
          |> String.split("\n", trim: true),
        event = JSON.decode!(line),
        event["kind"] == "heavy_end",
        do: event["data"]
  end

  describe "testing/FR-1416/S1" do
    @describetag scenario: "testing/FR-1416/S1"

    test "a holder past the wall time ends", %{tmp_dir: dir} do
      context = queue(dir)
      bound(context, "hold_max_minutes: 0.05, hang_minutes: 0")

      run =
        holder(
          context,
          "mix prepush",
          "echo $$ > pid-cmd; while :; do echo tick; sleep 0.2; done"
        )

      heard(run, "tick")
      {lines, status} = ended(run)

      assert status == 124, inspect({status, lines})
      assert List.last(lines) =~ "mix prepush ended: held", inspect(lines)
      assert List.last(lines) =~ "over the bound of 0.05 min"
      refute alive?(dir |> Path.join("pid-cmd") |> File.read!() |> String.trim())
      assert free?(seat_port(context))
      assert [%{"end" => "wall_time"}] = heavy_ends(dir)
    end
  end

  describe "testing/FR-1416/S2" do
    @describetag scenario: "testing/FR-1416/S2"

    test "a silent idle holder ends", %{tmp_dir: dir} do
      context = queue(dir)
      bound(context, "hold_max_minutes: 0, hang_minutes: 0.05")

      run = holder(context, "mix prepush", "read line")
      heard(run, "in")
      waiter = holder(context, "mix test.lanes", "read line")
      heard(waiter, "is waiting for")

      {lines, status} = ended(run)

      assert status == 124, inspect({status, lines})
      assert List.last(lines) =~ "printed nothing and used no CPU for", inspect(lines)
      heard(waiter, "in")
      assert [%{"end" => "hung"} | _] = heavy_ends(dir)
    end

    # A loop staging prepush held its seat and a test lane slot at 0% CPU with
    # no OS child (dev1, 2026-11-21): the silence is in the holder's own VM.
    test "a holder idle in its own VM, holding a lane slot and no OS process, ends", %{
      tmp_dir: dir
    } do
      context = queue(dir)
      bound(context, "hold_max_minutes: 0, hang_minutes: 0.05")

      run =
        beam_holder(context, "mix prepush", """
        Gatehouse.HeavyRun.slot("lane", fn _env -> Process.sleep(:infinity) end)
        """)

      heard(run, "in")
      {lines, status} = ended(run)

      assert status == 124, inspect({status, lines})
      assert List.last(lines) =~ "printed nothing and used no CPU for", inspect(lines)
      assert free?(seat_port(context))
      assert [%{"end" => "hung"} | _] = heavy_ends(dir)
    end
  end

  describe "testing/FR-1416/S3" do
    @describetag scenario: "testing/FR-1416/S3"

    test "a talking holder under the bound holds on", %{tmp_dir: dir} do
      context = queue(dir)
      bound(context, "hold_max_minutes: 1, hang_minutes: 0.05")

      %{port: port} =
        run = holder(context, "mix prepush", "while :; do echo tick; sleep 0.2; done")

      heard(run, "tick")
      # Past the 3 s hang_minutes of 0.05.
      refute_receive {^port, {:exit_status, _}}, 4_000
      refute free?(seat_port(context))
    end
  end

  describe "testing/FR-1477/S1" do
    @describetag scenario: "testing/FR-1477/S1"

    test "a holder that only waits on another seat ends", %{tmp_dir: dir} do
      context = queue(dir)
      context = %{context | env: [{"GATEHOUSE_MACHINE_SLOTS", "1"} | context.env]}
      bound(context, "hold_max_minutes: 0, hang_minutes: 0.05")
      # This process holds the machine's one test lane slot.
      {:ok, slot} =
        :gen_tcp.listen(seat_port(context) + 2, ip: {127, 0, 0, 1}, active: false)

      on_exit(fn -> :gen_tcp.close(slot) end)
      note = "machine slots: mix test.lanes waits, all 1 are held"

      run =
        beam_holder(context, "mix prepush", """
        spawn(fn -> Gatehouse.HeavyRun.slot("mix test.lanes", fn _env -> :ok end) end)

        Stream.repeatedly(fn ->
          Process.sleep(1_000)
          Gatehouse.HeavyRun.wait_note(#{inspect(note)})
        end)
        |> Stream.run()
        """)

      heard(run, "in")
      heard(run, note)
      {lines, status} = ended(run)

      assert status == 124, inspect({status, lines})
      assert Enum.count(lines, &(&1 == note)) >= 1, inspect(lines)

      assert List.last(lines) =~ "mix prepush ended: printed nothing and used no CPU for",
             inspect(lines)

      assert List.last(lines) =~ "; it last waited: #{note}", inspect(lines)
      assert free?(seat_port(context))
      assert [%{"end" => "hung"} | _] = heavy_ends(dir)
    end
  end

  describe "testing/FR-1477/S2" do
    @describetag scenario: "testing/FR-1477/S2"

    test "a holder that prints its own work holds on", %{tmp_dir: dir} do
      context = queue(dir)
      bound(context, "hold_max_minutes: 0, hang_minutes: 0.05")

      %{port: port} =
        run = holder(context, "mix prepush", "while :; do echo working; sleep 1; done")

      heard(run, "working")
      # Twice the 3 s hang_minutes of 0.05.
      refute_receive {^port, {:exit_status, _}}, 6_500
      refute free?(seat_port(context))
    end
  end
end
