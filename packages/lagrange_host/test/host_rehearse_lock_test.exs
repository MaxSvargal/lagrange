# protects: testing/FR-1008, a rehearsal and a push gate take turns on the heavy-run seat
defmodule LagrangeHost.HostRehearseLockTest do
  # Sync: each test holds a loopback port it found by closing a probe.
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  """

  # A child prints `booted` once its VM is up and the modules it runs are
  # loaded, and `beam/2` returns only then, so the waits that follow time
  # the heavy-run lock and not a VM boot under load.
  @booted """
  Code.ensure_loaded!(Gatehouse.HeavyRun)
  Code.ensure_loaded!(Mix.Tasks.Host.Rehearse)
  IO.puts("booted")
  """

  setup %{tmp_dir: root} do
    {:ok, probe} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(probe)
    :gen_tcp.close(probe)

    {:ok, signal} = :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}, active: false])
    {:ok, signal_port} = :inet.port(signal)

    bin = Path.join(root, "bin")
    calls = Path.join(root, "git.calls")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "git"), """
    #!/bin/bash
    [ "$1" = rev-parse ] && exit 128
    echo "$*" >> #{calls}
    exec 3<>/dev/tcp/127.0.0.1/#{signal_port}
    echo "$*" >&3
    read -r _ <&3
    exit 1
    """)

    File.chmod!(Path.join(bin, "git"), 0o755)

    env = [
      {~c"GATEHOUSE_HEAVY_PORT", to_charlist(port)},
      {~c"XDG_STATE_HOME", to_charlist(root)},
      {~c"GATEHOUSE_HEAVY_RUN", false},
      {~c"GATEHOUSE_HOST_HEAVY_RUNS", false},
      {~c"GATEHOUSE_HEAVY_RUNS", false},
      {~c"PATH", to_charlist(bin <> ":" <> System.get_env("PATH"))}
    ]

    {:ok, calls: calls, signal: signal, env: env}
  end

  defp beam(%{tmp_dir: root, env: env}, script) do
    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 65_536},
        {:args, paths ++ ["-e", @prelude <> @booted <> script]},
        {:cd, root},
        {:env, env}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    booted(port, [])
    port
  end

  defp booted(port, lines) do
    receive do
      {^port, {:data, {:eol, "booted"}}} ->
        :ok

      {^port, {:data, {:eol, line}}} ->
        booted(port, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before booting:\n#{Enum.join(Enum.reverse(lines), "\n")}")
    end
  end

  defp rehearse(context), do: beam(context, ~s|Mix.Tasks.Host.Rehearse.run(["demo"])|)

  defp prepush(context) do
    beam(context, """
    Gatehouse.HeavyRun.hold("mix prepush", fn ->
      IO.puts("in")
      IO.gets("")
    end)
    """)
  end

  # The waits below take as long as the work under the seat does, a copy of
  # the fixture under load among them: the module's timeout bounds a hang,
  # and a child that exits first fails at once.
  defp heard(port, text, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(port, text, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}:\n#{Enum.join(Enum.reverse(lines), "\n")}")
    end
  end

  defp git_called(%{signal: signal}) do
    {:ok, git} = :gen_tcp.accept(signal)
    {:ok, args} = :gen_tcp.recv(git, 0)
    {git, args}
  end

  defp git_returns(git), do: :gen_tcp.send(git, "\n")

  @tag subject: "testing/FR-1008/S1"
  test "testing/FR-1008/S1 a rehearsal runs nothing until the holder is out", context do
    holder = prepush(context)
    heard(holder, "in")

    rehearsal = rehearse(context)

    assert heard(rehearsal, "is waiting for") =~
             "mix host.rehearse demo is waiting for mix prepush"

    refute File.exists?(context.calls)

    Port.command(holder, "\n")
    {git, args} = git_called(context)
    assert args =~ "init"
    git_returns(git)
  end

  @tag subject: "testing/FR-1008/S2"
  test "testing/FR-1008/S2 a prepush waits for a rehearsal and names it", context do
    rehearse(context)
    {git, _args} = git_called(context)

    waiter = prepush(context)
    line = heard(waiter, "is waiting for")
    assert line =~ "mix prepush is waiting for mix host.rehearse demo (pid "

    git_returns(git)
    heard(waiter, "in")
  end
end
