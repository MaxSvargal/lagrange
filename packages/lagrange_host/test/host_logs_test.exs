defmodule LagrangeHost.HostLogsTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  describe "deployment/FR-079: host.logs reads the journal over ssh" do
    test "the unit and the time narrow the journal" do
      assert {:ok, {"ssh", ["max@h", "journalctl --no-pager -u axonn.service --since '1h ago'"]}} =
               LagrangeHost.Logs.command("max@h", "axonn.service", "1h ago")

      assert {:ok, {"ssh", ["max@h", "journalctl --no-pager"]}} =
               LagrangeHost.Logs.command("max@h", nil, nil)
    end

    test "a unit or time that could reach the remote shell is refused" do
      assert {:error, _} = LagrangeHost.Logs.command("max@h", "x; rm -rf /", nil)
      assert {:error, _} = LagrangeHost.Logs.command("max@h", nil, "1h'; id #")
    end
  end

  describe "deployment/FR-079: host.rehearse runs a scenario" do
    defp product(root) do
      File.mkdir_p!(Path.join(root, "ops/ansible/molecule/mine"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

      File.write!(
        Path.join(root, "ops/ansible/tools.pin"),
        "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n"
      )

      LagrangeHost.load(root)
    end

    test "the image is built when missing, and the container is removed at the end", %{
      tmp_dir: root
    } do
      config = product(root)
      state = Path.join(root, "state")
      File.mkdir_p!(state)
      File.write!(Path.join(state, "rehearse_ed25519"), "k")
      File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAA\n")
      log = :ets.new(:log, [:public, :bag])

      runner = fn exe, args, _opts ->
        :ets.insert(log, {exe, args})
        if match?(["image", "inspect" | _], args), do: {"", 1}, else: {"", 0}
      end

      assert :ok = LagrangeHost.Molecule.run(config, root, "mine", runner: runner, state: state)

      calls = :ets.tab2list(log)
      assert Enum.any?(calls, &match?({"docker", ["build" | _]}, &1))

      assert Enum.any?(
               calls,
               &match?(
                 {"uvx", ["--from", "molecule==25.6.0", "molecule", "test", "-s", "mine"]},
                 &1
               )
             )

      assert Enum.any?(calls, &match?({"docker", ["rm", "-f", "axonn-lima"]}, &1))
    end

    test "an unknown scenario names the ones there are", %{tmp_dir: root} do
      config = product(root)

      assert_raise ArgumentError, ~r/mine/, fn -> LagrangeHost.Molecule.run(config, root, "nope") end
    end
  end
end
