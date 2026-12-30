defmodule Gatehouse.GateTermTest do
  # protects: testing/FR-1278, a gate ended by SIGTERM says its phase, frees its seat and exits 143
  # guards: Gatehouse.Gates.main/3, Gatehouse.HeavyRun.hold/3
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # A prepush whose one step says it started and waits on a stdin nothing writes.
  @gate """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)

  defmodule Gate do
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "slow",
          run: fn _ ->
            IO.puts("step in")
            IO.gets("")
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  Gatehouse.Config.put_override(:root, File.cwd!())
  Gatehouse.Gates.main(:prepush, gates: Gate)
  """

  setup %{tmp_dir: dir} do
    gate = Path.join(dir, "gate")
    File.mkdir_p!(gate)
    {_, 0} = System.cmd("git", ~w(init -b main -q), cd: gate)
    File.write!(Path.join(gate, ".git/info/exclude"), "*\n")

    port = Gatehouse.Ports.heavy_port()

    env =
      for {name, value} <- [
            {"XDG_STATE_HOME", dir},
            {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
            {"GATEHOUSE_HEAVY_RUN", nil},
            {"GATEHOUSE_HEAVY_RUNS", "1"},
            {"GATEHOUSE_HOST_HEAVY_RUNS", "0"},
            {"GATEHOUSE_HEAVY_WAIT_MS", nil},
            {"GATEHOUSE_PREPUSH_BY", "orchestrator"},
            {"GATEHOUSE_TEST_PASSES", nil}
          ],
          do: {to_charlist(name), if(value, do: to_charlist(value), else: false)}

    %{gate: gate, env: env, port: port}
  end

  defp gate_beam(%{gate: gate, env: env}) do
    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path ++ ["-e", @gate]},
        {:cd, gate},
        {:env, env}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
  end

  defp term(%{pid: pid}), do: {_, 0} = System.cmd("kill", ["-TERM", to_string(pid)])

  defp heard(%{port: port} = beam, text, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before #{text}:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    after
      60_000 -> flunk("nothing said #{text}:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    end
  end

  defp until_exit(%{port: port} = beam, within \\ 60_000, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} -> until_exit(beam, within, [line | lines])
      {^port, {:exit_status, status}} -> {status, Enum.join(Enum.reverse(lines), "\n")}
    after
      within -> flunk("no exit:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    end
  end

  @tag scenario: "testing/FR-1278/S1"
  test "testing/FR-1278/S1 terminated while waiting", context do
    holder = gate_beam(context)
    heard(holder, "step in")
    waiter = gate_beam(context)
    heard(waiter, "is waiting for")

    term(waiter)

    {status, out} = until_exit(waiter)
    assert status == 143, out
    assert out =~ "terminated while waiting for the seat", out
    refute out =~ "step in", out
  end

  @tag scenario: "testing/FR-1278/S2"
  test "testing/FR-1278/S2 terminated while running", context do
    holder = gate_beam(context)
    heard(holder, "step in")
    assert {:error, :eaddrinuse} = listen(context)

    term(holder)

    {status, out} = until_exit(holder, 5_000)
    assert status == 143, out
    assert out =~ ~r/terminated while running .*\bslow\b/, out

    assert {:ok, socket} = listen(context)
    :gen_tcp.close(socket)
  end

  defp listen(%{port: port}), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1})
end
