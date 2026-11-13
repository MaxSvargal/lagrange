defmodule LagrangeHost.MoleculeTurnTest do
  # Sync: each test holds a loopback port it found by closing a probe.
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 60_000

  setup %{tmp_dir: root} do
    {:ok, probe} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(probe)
    :gen_tcp.close(probe)

    bin = Path.join(root, "bin")
    calls = Path.join(root, "docker.calls")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "docker"), "#!/bin/sh\necho \"$*\" >> #{calls}\nexit 1\n")
    File.chmod!(Path.join(bin, "docker"), 0o755)

    File.mkdir_p!(Path.join(root, "ops/ansible/molecule/mine"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    File.write!(
      Path.join(root, "ops/ansible/tools.pin"),
      "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n"
    )

    env = [
      {~c"GATEHOUSE_HEAVY_PORT", to_charlist(port)},
      {~c"XDG_STATE_HOME", to_charlist(root)},
      {~c"GATEHOUSE_HEAVY_RUN", false},
      {~c"GATEHOUSE_HOST_HEAVY_RUNS", false},
      {~c"GATEHOUSE_HEAVY_RUNS", false},
      {~c"PATH", to_charlist(bin <> ":" <> System.get_env("PATH"))}
    ]

    {:ok, port: port, calls: calls, env: env}
  end

  defp molecule(%{tmp_dir: root, env: env}, opts) do
    script = """
    config = LagrangeHost.load(#{inspect(root)})
    state = #{inspect(Path.join(root, "state"))}
    result = LagrangeHost.Molecule.run(config, #{inspect(root)}, "mine", [state: state] ++ #{opts})
    IO.puts("result: " <> inspect(result, limit: 3))
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :stderr_to_stdout,
        {:line, 65_536},
        {:args, paths ++ ["-e", script]},
        {:cd, root},
        {:env, env}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    port
  end

  defp result(port) do
    receive do
      {^port, {:data, {:eol, "result: " <> result}}} -> result
      {^port, {:data, {:eol, _line}}} -> result(port)
    after
      30_000 -> flunk("Molecule.run returned nothing")
    end
  end

  @tag subject: "testing/FR-935/S7"
  test "testing/FR-935/S7 a real scenario calls nothing until the lock frees", context do
    %{port: lock, calls: calls} = context
    {:ok, socket} = :gen_tcp.listen(lock, ip: {127, 0, 0, 1})

    port = molecule(context, "[]")

    assert_receive {^port, {:data, {:eol, "heavy run: molecule mine is waiting for" <> _}}},
                   30_000

    refute File.exists?(calls)

    :gen_tcp.close(socket)

    assert result(port) =~ ":error"
    assert File.read!(calls) =~ "image inspect"
  end

  @tag subject: "testing/FR-935/S7"
  test "testing/FR-935/S7 a stub runner does not wait", context do
    {:ok, socket} = :gen_tcp.listen(context.port, ip: {127, 0, 0, 1})
    on_exit(fn -> :gen_tcp.close(socket) end)

    port = molecule(context, ~s|[runner: fn _exe, _args, _opts -> {"", 1} end]|)

    assert result(port) =~ ~s|{:error, "key"|
  end
end
