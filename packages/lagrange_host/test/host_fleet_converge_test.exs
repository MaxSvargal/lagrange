# protects: a host repository that names a fleet converges with its derived values, a row's own forward kept, and a hand check-host row beside a fleet stops the converge (deployment/FR-479/S1, S2)
defmodule LagrangeHost.HostFleetConvergeTest do
  # Sync: cwd -- host.converge reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @loop_vars "ops/ansible/inventory/group_vars/all/loop.yml"

  defp root(dir, extra \\ "") do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    File.write!(Path.join(root, "ops/host.exs"), ~s(%{kind: :loop_host, fleet: "../fleet.exs"}\n))

    File.write!(Path.join(root, @loop_vars), """
    lagrange_loop_group: loopers
    lagrange_loop_owner: {name: dev1}
    lagrange_loop_repos:
      - {name: lagrange, branch: main}
      - {name: resher, branch: main, forward: "git@example.test:resher.git"}
    lagrange_loop_claude_accounts:
      - {name: dev1}
    #{extra}
    """)

    File.write!(
      Path.join(dir, "fleet.exs"),
      inspect(%{
        hosts: [
          # resher is no fleet product here, so its row keeps its own forward (SCR-001)
          %{name: "dev", ssh: "dev1@192.0.2.20", role: :loop, products: ["lagrange"]},
          %{
            name: "check",
            ssh: "gate@192.0.2.30",
            role: :check,
            products: ["lagrange"],
            host_key: "ssh-ed25519 HOSTCHECK"
          }
        ]
      })
    )

    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  defp converge(root) do
    test = self()

    runner = fn _exe, args, _opts ->
      vars =
        args
        |> Enum.chunk_every(2, 1, :discard)
        |> Enum.find_value(fn
          ["-e", "@" <> file] -> file |> File.read!() |> JSON.decode!()
          _ -> nil
        end)

      send(test, {:vars, vars})
      {"", 0}
    end

    File.cd!(root, fn ->
      capture_io(fn ->
        result =
          try do
            Mix.Tasks.Host.Converge.run([],
              tools: fn _, _ -> :ok end,
              runner: runner,
              remote_runner: fn _, _, _ -> {"", 0} end,
              dirs: [LagrangeHost.package_roles()]
            )
          rescue
            e in Mix.Error -> {:error, e.message}
          end

        send(test, {:result, result})
      end)
    end)

    receive do
      {:result, {:error, message}} -> {:error, message}
      {:result, _} -> receive(do: ({:vars, vars} -> {:ok, vars}))
    end
  end

  @tag scenario: "deployment/FR-479/S1"
  test "the converge carries the derived forward and keeps a row's own", %{tmp_dir: dir} do
    assert {:ok, vars} = converge(root(dir))

    assert %{"lagrange_fleet" => fleet, "lagrange_loop_repos" => repos} = vars
    assert fleet["known_hosts"] == ["192.0.2.30 ssh-ed25519 HOSTCHECK"]
    assert fleet["seats"] =~ "gate@192.0.2.30"

    assert %{
             "forward" => "gate@192.0.2.30:/srv/git/lagrange.git",
             "forward_key" => "/etc/lagrange/fleet.key"
           } = Enum.find(repos, &(&1["name"] == "lagrange"))

    resher = Enum.find(repos, &(&1["name"] == "resher"))
    assert resher["forward"] == "git@example.test:resher.git"
    refute Map.has_key?(resher, "forward_key")
  end

  @tag scenario: "deployment/FR-479/S2"
  test "a hand check-host row beside a fleet stops the converge", %{tmp_dir: dir} do
    root = root(dir, "lagrange_loop_check_hosts: [{host: gate@192.0.2.30, repos: [lagrange]}]")

    assert {:error, message} = converge(root)
    assert message =~ "lagrange_loop_check_hosts"
    assert message =~ "fleet.exs"
    refute_received {:vars, _}
  end

  @tag scenario: "deployment/FR-2045/S1"
  test "a row's own forward to a host of the fleet stops the converge, one elsewhere does not",
       %{tmp_dir: dir} do
    root = root(dir)
    vars = Path.join(root, @loop_vars)

    File.write!(
      vars,
      String.replace(
        File.read!(vars),
        ~s(forward: "git@example.test:resher.git"),
        ~s(forward: "gate@192.0.2.30:/srv/git/resher.git")
      )
    )

    assert {:error, message} = converge(root)
    assert message =~ ~s("resher") and message =~ "fleet.exs", message
    refute_received {:vars, _}

    assert {:ok, %{"lagrange_loop_repos" => repos}} = converge(root(dir))
    assert %{"forward_from" => "dev"} = Enum.find(repos, &(&1["name"] == "lagrange"))
  end
end
