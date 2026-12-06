# protects: one fleet file derives each host's forwards, authorized keys, peers and seats, and refuses a malformed row (deployment/FR-478/S1 to S3)
# protects: a fleet forward to a check host is never held at green, one to a loop host or a row's own forward is (deployment/FR-1529/S1 to S3)
defmodule LagrangeHost.HostFleetDeriveTest do
  use ExUnit.Case, async: true

  alias LagrangeHost.Fleet

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @git_shell ~s(restrict,command="git-shell -c \\"$SSH_ORIGINAL_COMMAND\\"")

  @hosts [
    %{
      name: "dev",
      ssh: "dev1@10.0.0.1",
      role: :loop,
      products: ["lagrange", "resher"],
      host_key: "ssh-ed25519 HOSTDEV",
      fleet_key: "ssh-ed25519 KEYDEV"
    },
    %{
      name: "check",
      ssh: "gate@10.0.0.2",
      role: :check,
      products: ["lagrange", "resher"],
      host_key: "ssh-ed25519 HOSTCHECK",
      fleet_key: "ssh-ed25519 KEYCHECK"
    },
    %{
      name: "loop2",
      ssh: "loop@10.0.0.3",
      role: :loop,
      products: ["lagrange", "shop"],
      host_key: "ssh-ed25519 HOSTLOOP2",
      fleet_key: "ssh-ed25519 KEYLOOP2"
    }
  ]

  defp fleet(dir, hosts \\ @hosts) do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{hosts: hosts}, limit: :infinity))
    {:ok, fleet} = Fleet.read(path)
    fleet
  end

  defp seats(text) do
    {seats, _} = Code.eval_string(text)
    for {repo, list} <- seats, into: %{}, do: {repo, for({name, _} <- list, do: name)}
  end

  @tag scenario: "deployment/FR-478/S1"
  test "each product's hosts form a chain in row order", %{tmp_dir: dir} do
    fleet = fleet(dir)

    assert {:ok, dev} = Fleet.derive(fleet, "dev")
    assert {:ok, check} = Fleet.derive(fleet, "check")
    assert {:ok, loop2} = Fleet.derive(fleet, "loop2")

    assert dev.forwards == %{
             "lagrange" => "gate@10.0.0.2:/srv/git/lagrange.git",
             "resher" => "gate@10.0.0.2:/srv/git/resher.git"
           }

    assert check.forwards == %{"lagrange" => "loop@10.0.0.3:/srv/git/lagrange.git"}
    assert loop2.forwards == %{}

    assert check.authorized == ["restrict ssh-ed25519 KEYDEV", "restrict ssh-ed25519 KEYLOOP2"]
    assert loop2.authorized == [@git_shell <> " ssh-ed25519 KEYCHECK"]
    assert dev.authorized == []

    assert dev.known_hosts == ["10.0.0.2 ssh-ed25519 HOSTCHECK"]
    assert check.peers == ["10.0.0.3"]
  end

  @tag scenario: "deployment/FR-478/S2"
  test "a loop host's seats are the check hosts of its products", %{tmp_dir: dir} do
    fleet = fleet(dir)

    assert {:ok, %{seats: dev}} = Fleet.derive(fleet, "dev")
    assert {:ok, %{seats: loop2}} = Fleet.derive(fleet, "loop2")
    assert {:ok, %{seats: nil}} = Fleet.derive(fleet, "check")

    assert seats(dev) == %{"lagrange" => ["check"], "resher" => ["check"]}
    assert seats(loop2) == %{"lagrange" => ["check"]}

    {[{"lagrange", [{"check", opts}]} | _], _} = Code.eval_string(dev)
    assert opts[:host] == "gate@10.0.0.2"
    assert opts[:remote] == "gate@10.0.0.2:/srv/git/lagrange.git"

    assert {:ok, %{check_hosts: dev_checks}} = Fleet.derive(fleet, "dev")
    assert {:ok, %{check_hosts: loop2_checks}} = Fleet.derive(fleet, "loop2")
    assert {:ok, %{check_hosts: []}} = Fleet.derive(fleet, "check")
    key = "/etc/lagrange/fleet.key"

    assert dev_checks == [
             %{"host" => "gate@10.0.0.2", "repos" => ["lagrange", "resher"], "key" => key}
           ]

    assert loop2_checks == [%{"host" => "gate@10.0.0.2", "repos" => ["lagrange"], "key" => key}]
  end

  @tag scenario: "deployment/FR-478/S3"
  test "a duplicate name is refused, naming it", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{hosts: [hd(@hosts), hd(@hosts)]}))

    assert {:error, message} = Fleet.read(path)
    assert message =~ ~s("dev")
    assert message =~ path
  end

  @tag scenario: "deployment/FR-484/S2"
  test "a workstation's key reaches the check hosts only", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")

    File.write!(
      path,
      inspect(%{hosts: @hosts, workstations: [%{name: "mac", key: "ssh-ed25519 KEYMAC"}]},
        limit: :infinity
      )
    )

    {:ok, fleet} = Fleet.read(path)

    assert {:ok, check} = Fleet.derive(fleet, "check")
    assert {:ok, dev} = Fleet.derive(fleet, "dev")

    assert "restrict ssh-ed25519 KEYMAC" in check.authorized
    refute Enum.any?(dev.authorized, &(&1 =~ "KEYMAC"))
  end

  @tag scenario: "deployment/FR-1529/S1"
  test "a fleet forward to a check host carries main", %{tmp_dir: dir} do
    fleet = fleet(dir, Enum.take(@hosts, 2))

    assert {:ok, dev} = Fleet.derive(fleet, "dev")
    assert dev.forward_holds == %{"lagrange" => false, "resher" => false}

    assert [%{"forward_hold" => false, "forward" => "gate@10.0.0.2:/srv/git/lagrange.git"}] =
             Fleet.forward_rows(dev, [%{"name" => "lagrange", "branch" => "main"}])
  end

  @tag scenario: "deployment/FR-1529/S2"
  test "a fleet forward to a loop host keeps the hold", %{tmp_dir: dir} do
    fleet = fleet(dir)

    assert {:ok, check} = Fleet.derive(fleet, "check")
    assert check.forward_holds == %{"lagrange" => true}

    assert [%{"forward_hold" => true, "forward" => "loop@10.0.0.3:/srv/git/lagrange.git"}] =
             Fleet.forward_rows(check, [%{"name" => "lagrange", "branch" => "main"}])
  end

  @tag scenario: "deployment/FR-1529/S3"
  test "a row with its own forward gets no forward_hold", %{tmp_dir: dir} do
    {:ok, dev} = Fleet.derive(fleet(dir), "dev")
    row = %{"name" => "lagrange", "branch" => "main", "forward" => "git@github.com:o/l.git"}

    assert [^row] = Fleet.forward_rows(dev, [row])
  end

  @tag scenario: "deployment/FR-2042/S1"
  test "without `primary` the first loop row heads each chain it holds", %{tmp_dir: dir} do
    fleet = fleet(dir)

    assert {:ok, dev} = Fleet.derive(fleet, "dev")
    assert {:ok, check} = Fleet.derive(fleet, "check")
    assert {:ok, loop2} = Fleet.derive(fleet, "loop2")

    assert {dev.primary, check.primary, loop2.primary} == {true, false, false}
    assert dev.targets == %{}

    assert check.targets == %{
             "lagrange" => %{
               "primary" => "dev1@10.0.0.1:/srv/git/lagrange.git",
               "from" => ["dev", "loop2"]
             },
             "resher" => %{"primary" => "dev1@10.0.0.1:/srv/git/resher.git", "from" => ["dev"]}
           }

    assert loop2.targets == %{
             "lagrange" => %{
               "primary" => "dev1@10.0.0.1:/srv/git/lagrange.git",
               "from" => ["check"]
             }
           }
  end

  @tag scenario: "deployment/FR-2042/S2"
  test "a declared primary heads each chain it holds and the old head becomes its target",
       %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{primary: "loop2", hosts: @hosts}, limit: :infinity))
    {:ok, fleet} = Fleet.read(path)

    assert {:ok, dev} = Fleet.derive(fleet, "dev")
    assert {:ok, loop2} = Fleet.derive(fleet, "loop2")
    assert {:ok, check} = Fleet.derive(fleet, "check")

    assert {dev.primary, loop2.primary} == {false, true}
    assert loop2.forwards == %{"lagrange" => "dev1@10.0.0.1:/srv/git/lagrange.git"}
    assert loop2.targets == %{}

    assert dev.forwards == %{
             "lagrange" => "gate@10.0.0.2:/srv/git/lagrange.git",
             "resher" => "gate@10.0.0.2:/srv/git/resher.git"
           }

    assert dev.targets == %{
             "lagrange" => %{
               "primary" => "loop@10.0.0.3:/srv/git/lagrange.git",
               "from" => ["loop2"]
             }
           }

    assert check.targets["lagrange"]["primary"] == "loop@10.0.0.3:/srv/git/lagrange.git"
    assert Enum.sort(check.targets["lagrange"]["from"]) == ["dev", "loop2"]
    assert (@git_shell <> " ssh-ed25519 KEYLOOP2") in dev.authorized
  end

  @tag scenario: "deployment/FR-2042/S3"
  test "a primary that is a check row or no row is refused, naming it", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")

    for {name, words} <- [{"check", "check host"}, {"gone", "no row"}] do
      File.write!(path, inspect(%{primary: name, hosts: @hosts}, limit: :infinity))
      assert {:error, message} = Fleet.read(path)
      assert message =~ inspect(name) and message =~ words, message
    end
  end

  test "an unknown role or a missing ssh is refused, naming the row", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")

    File.write!(path, inspect(%{hosts: [%{hd(@hosts) | role: :serve}]}))
    assert {:error, message} = Fleet.read(path)
    assert message =~ "dev" and message =~ "role"

    File.write!(path, inspect(%{hosts: [Map.delete(hd(@hosts), :ssh)]}))
    assert {:error, message} = Fleet.read(path)
    assert message =~ "dev" and message =~ "ssh"
  end
end
