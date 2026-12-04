defmodule LagrangeHost.HostLogsTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "deployment/FR-079: host.logs reads the journal over ssh" do
    test "the unit and the time narrow the journal" do
      assert {:ok, {"ssh", ["max@h", "journalctl --no-pager -u acme.service --since '1h ago'"]}} =
               LagrangeHost.Logs.command("max@h", "acme.service", "1h ago")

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

    @tag scenario: "deployment/FR-096/S5"
    @tag subject: "deployment/FR-096/S5/molecule-takes-the-pinned-core"
    test "the image is built when missing, and the container is removed at the end", %{
      tmp_dir: root
    } do
      config = product(root)
      state = Path.join(root, "state")
      File.mkdir_p!(state)
      File.write!(Path.join(state, "rehearse_ed25519"), "k")
      File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAA\n")
      log = :ets.new(:log, [:public, :bag])

      runner = fn exe, args, opts ->
        :ets.insert(log, {exe, args, opts[:env]})

        case args do
          ["image", "inspect" | _] -> {"", 1}
          ["port" | _] -> {"127.0.0.1:49153\n[::1]:49153\n", 0}
          _ -> {"", 0}
        end
      end

      assert :ok = LagrangeHost.Molecule.run(config, root, "mine", runner: runner, state: state)

      calls = :ets.tab2list(log) |> Enum.map(fn {exe, args, _env} -> {exe, args} end)
      assert Enum.any?(calls, &match?({"docker", ["build" | _]}, &1))

      assert Enum.any?(
               calls,
               &match?(
                 {"uvx",
                  [
                    "--from",
                    "molecule==25.6.0",
                    "--with",
                    "ansible-core==2.18.6",
                    "molecule",
                    "test",
                    "-s",
                    "mine"
                  ]},
                 &1
               )
             )

      [name] = for {"docker", ["run", "-d", "--name", name | _]} <- calls, do: name
      assert {"docker", ["rm", "-f", "-v", name]} in calls
      assert {"docker", ["port", name, "22/tcp"]} in calls
      assert Enum.any?(calls, &match?({"ssh", ["-i", _, "-p", "49153" | _]}, &1))
    end

    @tag subject: "deployment/FR-098/S4"
    test "deployment/FR-098/S4 -- two runs use their own container and port", %{tmp_dir: root} do
      config = product(root)
      state = Path.join(root, "state")
      File.mkdir_p!(state)
      File.write!(Path.join(state, "rehearse_ed25519"), "k")
      File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAA\n")
      log = :ets.new(:log, [:public, :bag])

      runner = fn exe, args, _opts ->
        :ets.insert(log, {exe, args})
        if match?(["port" | _], args), do: {"127.0.0.1:49200\n", 0}, else: {"", 0}
      end

      assert :ok = LagrangeHost.Molecule.run(config, root, "mine", runner: runner, state: state)
      assert :ok = LagrangeHost.Molecule.run(config, root, "mine", runner: runner, state: state)

      calls = :ets.tab2list(log)
      runs = for {"docker", ["run", "-d", "--name", name | rest]} <- calls, do: {name, rest}
      assert [{a, rest}, {b, _}] = runs
      assert a != b
      assert "127.0.0.1::22" in rest
      removed = for {"docker", ["rm", "-f", "-v", name]} <- calls, do: name
      assert Enum.sort(removed) == Enum.sort([a, b])
    end

    @tag scenario: "deployment/FR-098/S4"
    test "a port another engine holds is given up for a new one", %{tmp_dir: root} do
      config = product(root)
      state = Path.join(root, "state")
      File.mkdir_p!(state)
      File.write!(Path.join(state, "rehearse_ed25519"), "k")
      File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAA\n")
      log = :ets.new(:log, [:public, :ordered_set])

      busy =
        "2f568a3f907e\ndocker: Error response from daemon: failed to set up container networking: " <>
          "driver failed programming external connectivity on endpoint x: error while calling " <>
          "RootlessKit PortManager.AddPort(): listen tcp4 127.0.0.1:35052: bind: address already in use\n"

      runner = fn exe, args, _opts ->
        :ets.insert(log, {System.unique_integer([:monotonic]), exe, args})
        runs = for {_, "docker", ["run" | _]} <- :ets.tab2list(log), do: :run

        case args do
          ["run" | _] when length(runs) == 1 -> {busy, 125}
          ["port" | _] -> {"127.0.0.1:35053\n", 0}
          _ -> {"", 0}
        end
      end

      assert :ok = LagrangeHost.Molecule.run(config, root, "mine", runner: runner, state: state)

      docker =
        for {_, exe, args} <- :ets.tab2list(log), exe in ["docker", "ssh"], do: [exe | args]

      [name] = Enum.uniq(for ["docker", "run", "-d", "--name", name | _] <- docker, do: name)

      assert [
               ["docker", "run" | first],
               ["docker", "rm", "-f", "-v", ^name],
               ["docker", "run" | second],
               ["docker", "port", ^name, "22/tcp"],
               ["ssh", "-i", _, "-p", "35053" | _] | _
             ] = Enum.drop_while(docker, &(not match?(["docker", "run" | _], &1)))

      assert "127.0.0.1::22" in first
      assert "127.0.0.1::22" in second
      assert List.last(docker) == ["docker", "rm", "-f", "-v", name]
    end

    test "the collections beside the scenario are installed before molecule runs", %{
      tmp_dir: root
    } do
      config = product(root)
      File.write!(Path.join(root, "ops/ansible/requirements.yml"), "collections: []\n")
      state = Path.join(root, "state")
      File.mkdir_p!(state)
      File.write!(Path.join(state, "rehearse_ed25519"), "k")
      File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAA\n")
      log = :ets.new(:log, [:public, :ordered_set])

      runner = fn exe, args, _opts ->
        :ets.insert(log, {System.unique_integer([:monotonic]), exe, args})
        if match?(["port" | _], args), do: {"127.0.0.1:49200\n", 0}, else: {"", 0}
      end

      assert :ok = LagrangeHost.Molecule.run(config, root, "mine", runner: runner, state: state)

      uvx = for {_, "uvx", args} <- :ets.tab2list(log), do: args

      assert [
               ["--from", "ansible-core==2.18.6", "ansible-galaxy" | galaxy],
               ["--from", "molecule==25.6.0" | _]
             ] = uvx

      assert "--force" in galaxy
      assert File.regular?(Path.join(root, "ops/ansible/.collections/.requirements.sha256"))
    end

    test "an unknown scenario names the ones there are", %{tmp_dir: root} do
      config = product(root)

      assert_raise ArgumentError, ~r/mine/, fn ->
        LagrangeHost.Molecule.run(config, root, "nope")
      end
    end
  end
end
