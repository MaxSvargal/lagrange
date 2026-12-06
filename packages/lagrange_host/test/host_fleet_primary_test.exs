# protects: `mix host.fleet primary` hands the old primary's refs to the new one before the fleet changes, swaps their roles, converges the old primary first, and leaves the fleet unchanged when a ref cannot move (deployment/FR-2044/S1 to S3), and keeps every role when the new primary already holds :loop (deployment/FR-2201/S4)
defmodule LagrangeHost.HostFleetPrimaryTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeHost.Fleet

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @hosts [
    %{name: "dev", ssh: "dev1@10.0.0.1", role: :loop, products: ["lagrange", "shop"], dir: "dev"},
    %{name: "check", ssh: "gate@10.0.0.2", role: :check, products: ["lagrange"], dir: "check"},
    %{name: "loop2", ssh: "loop@10.0.0.3", role: :loop, products: ["lagrange"], dir: "loop2"},
    %{name: "other", ssh: "o@10.0.0.4", role: :loop, products: ["blog"], dir: "other"}
  ]

  defp fleet!(dir) do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{hosts: @hosts}, limit: :infinity))
    path
  end

  defp deps(test, refusal \\ nil) do
    [
      transfer: fn old, new, product ->
        send(test, {:step, {:transfer, old.name, new.name, product}})
        refusal || :ok
      end,
      converge: fn dir ->
        send(test, {:step, {:converge, Path.basename(dir)}})
        :ok
      end
    ]
  end

  defp switch(argv, deps) do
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

  defp steps(acc \\ []) do
    receive do
      {:step, step} -> steps([step | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "deployment/FR-2044/S1"
  test "the new primary takes the old one's refs, then the fleet flips, then the old converges first",
       %{tmp_dir: dir} do
    path = fleet!(dir)

    assert :ok = switch(["primary", "check", "--fleet", path], deps(self()))

    assert steps() == [
             {:transfer, "dev", "check", "lagrange"},
             {:converge, "dev"},
             {:converge, "check"},
             {:converge, "loop2"}
           ]

    {:ok, fleet} = Fleet.read(path)
    assert fleet.primary == "check"
    assert Fleet.primary(fleet).name == "check"
    assert Fleet.host(fleet, "check").role == :loop
    assert Fleet.host(fleet, "dev").role == :check
    assert Fleet.host(fleet, "other").role == :loop
  end

  @tag scenario: "deployment/FR-2044/S2"
  test "a ref the new primary cannot fast-forward stops the switch with the fleet unchanged",
       %{tmp_dir: dir} do
    path = fleet!(dir)
    before = File.read!(path)
    refusal = {:error, "!\trefs/heads/main:refs/heads/main\t[rejected] (non-fast-forward)"}

    assert {:error, message} =
             switch(["primary", "check", "--fleet", path], deps(self(), refusal))

    assert message =~ "refs/heads/main" and message =~ "unchanged", message
    assert steps() == [{:transfer, "dev", "check", "lagrange"}]
    assert File.read!(path) == before
  end

  @tag scenario: "deployment/FR-2044/S3"
  test "the primary already, or a host the fleet lacks, is refused before anything runs",
       %{tmp_dir: dir} do
    path = fleet!(dir)

    assert {:error, message} = switch(["primary", "dev", "--fleet", path], deps(self()))
    assert message =~ "primary already"

    assert {:error, message} = switch(["primary", "gone", "--fleet", path], deps(self()))
    assert message =~ ~s("gone")

    assert steps() == []
  end

  @tag scenario: "deployment/FR-2201/S4"
  test "a row of both roles becomes the primary with every row's role kept", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")
    hosts = List.update_at(@hosts, 1, &%{&1 | role: [:loop, :check]})
    File.write!(path, inspect(%{hosts: hosts}, limit: :infinity))

    assert :ok = switch(["primary", "check", "--fleet", path], deps(self()))

    {:ok, fleet} = Fleet.read(path)
    assert Fleet.primary(fleet).name == "check"
    assert Enum.map(fleet.hosts, & &1.role) == Enum.map(hosts, & &1.role)
  end
end
