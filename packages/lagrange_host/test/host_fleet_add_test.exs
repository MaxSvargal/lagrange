# protects: `mix host.fleet add` scans, records and converges a new host and then only the hosts sharing a product with it, and refuses a name the fleet holds before anything runs (deployment/FR-481/S1, S2)
defmodule LagrangeHost.HostFleetAddTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeHost.Fleet

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp setup_fleet(dir) do
    for host <- ~w(dev other check) do
      File.mkdir_p!(Path.join(dir, "#{host}/ops"))
      File.write!(Path.join(dir, "#{host}/ops/host.exs"), "%{kind: :loop_host}\n")
    end

    path = Path.join(dir, "fleet.exs")

    File.write!(
      path,
      inspect(%{
        hosts: [
          %{name: "dev", ssh: "dev1@10.0.0.1", role: :loop, products: ["lagrange"], dir: "dev"},
          %{name: "other", ssh: "o@10.0.0.2", role: :loop, products: ["axonn"], dir: "other"}
        ]
      })
    )

    path
  end

  defp deps(test) do
    [
      scan: fn address ->
        send(test, {:scan, address})
        {:ok, "ssh-ed25519 HOST#{address}"}
      end,
      converge: fn dir ->
        send(test, {:converge, Path.basename(dir)})
        :ok
      end,
      fleet_key: fn ssh ->
        send(test, {:fleet_key, ssh})
        {:ok, "ssh-ed25519 FLEET#{ssh}"}
      end
    ]
  end

  defp add(argv, deps) do
    capture_io(fn ->
      result =
        try do
          Mix.Tasks.Host.Fleet.run(argv, deps)
        rescue
          e in Mix.Error -> {:error, e.message}
        end

      send(self(), {:result, result})
    end)

    receive(do: ({:result, result} -> result))
  end

  @tag scenario: "deployment/FR-481/S1"
  test "a check host joins the loop hosts sharing its products", %{tmp_dir: dir} do
    path = setup_fleet(dir)

    add(
      ~w(add check gate@10.0.0.9 --role check --products lagrange --dir #{Path.join(dir, "check")} --fleet #{path}),
      deps(self())
    )

    assert {:ok, fleet} = Fleet.read(path)
    check = Fleet.host(fleet, "check")
    assert check.role == :check
    assert check.products == ["lagrange"]
    assert check.host_key == "ssh-ed25519 HOST10.0.0.9"
    assert check.fleet_key == "ssh-ed25519 FLEETgate@10.0.0.9"
    assert check.dir == "check"

    assert {%{fleet: "../fleet.exs"}, _} = Code.eval_file(Path.join(dir, "check/ops/host.exs"))

    assert_received {:scan, "10.0.0.9"}
    assert_received {:converge, "check"}
    assert_received {:fleet_key, "gate@10.0.0.9"}
    assert_received {:converge, "dev"}
    refute_received {:converge, "other"}
  end

  @tag scenario: "deployment/FR-481/S2"
  test "a name already in the fleet is refused", %{tmp_dir: dir} do
    path = setup_fleet(dir)
    before = File.read!(path)

    assert {:error, message} =
             add(
               ~w(add dev x@10.0.0.7 --role check --products lagrange --dir #{Path.join(dir, "check")} --fleet #{path}),
               deps(self())
             )

    assert message =~ ~s("dev")
    assert File.read!(path) == before
    refute_received {:scan, _}
    refute_received {:converge, _}
  end
end
