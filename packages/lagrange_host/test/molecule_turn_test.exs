defmodule LagrangeHost.MoleculeTurnTest do
  # Sync: it sets the lock's port and the path in the node's environment.
  use ExUnit.Case, async: false

  @moduletag :tmp_dir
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

    previous =
      for name <- ["GATEHOUSE_HEAVY_PORT", "XDG_STATE_HOME", "PATH"],
          do: {name, System.get_env(name)}

    System.put_env("GATEHOUSE_HEAVY_PORT", Integer.to_string(port))
    System.put_env("XDG_STATE_HOME", root)
    System.put_env("PATH", bin <> ":" <> System.get_env("PATH"))

    on_exit(fn ->
      for {name, nil} <- previous, do: System.delete_env(name)
      for {name, value} when is_binary(value) <- previous, do: System.put_env(name, value)
    end)

    File.mkdir_p!(Path.join(root, "ops/ansible/molecule/mine"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
    File.write!(Path.join(root, "ops/ansible/tools.pin"), "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n")

    {:ok, port: port, calls: calls, config: LagrangeHost.load(root)}
  end

  @tag subject: "testing/FR-935/S7"
  test "testing/FR-935/S7 a real scenario calls nothing until the lock frees", context do
    %{tmp_dir: root, port: port, calls: calls, config: config} = context
    {:ok, socket} = :gen_tcp.listen(port, ip: {127, 0, 0, 1})
    state = Path.join(root, "state")

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      run = Task.async(fn -> LagrangeHost.Molecule.run(config, root, "mine", state: state) end)

      Process.sleep(1_500)
      refute File.exists?(calls)

      :gen_tcp.close(socket)
      assert {:error, _step, _output} = Task.await(run, 30_000)
    end)

    assert File.read!(calls) =~ "image inspect"
  end

  @tag subject: "testing/FR-935/S7"
  test "testing/FR-935/S7 a stub runner does not wait", context do
    %{tmp_dir: root, port: port, config: config} = context
    {:ok, socket} = :gen_tcp.listen(port, ip: {127, 0, 0, 1})
    on_exit(fn -> :gen_tcp.close(socket) end)
    runner = fn _exe, _args, _opts -> {"", 1} end

    assert {:error, "key", _output} =
             LagrangeHost.Molecule.run(config, root, "mine",
               runner: runner,
               state: Path.join(root, "state")
             )
  end
end
