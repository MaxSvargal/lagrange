# protects: one fleet file derives each host's forwards, authorized keys, peers and seats, and refuses a malformed row (deployment/FR-478/S1 to S3)
# protects: a fleet row of both roles routes to its own seats first and admits its routers with restrict (deployment/FR-2201/S1 to S3, S5)
# protects: a fleet row whose checks: names a check host is that host's client, and a routing row with no key or a checks: entry that is no check host is refused (deployment/FR-2307/S1 to S3)
# protects: a fleet forward to a check host is never held at green, one to a loop host or a row's own forward is (deployment/FR-1529/S1 to S3)
# protects: a fallback check row comes last among a loop host's seats and is marked fallback (testing/FR-9184/S4)
# protects: a fallback seat or gate client of a loop host gets restrict, never git-shell, and no key twice (deployment/FR-478, testing/FR-9184)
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
    # dev heads both chains, so the hosts that hold its products push their claims and ids
    # to it (deployment/FR-2303) under git-shell, and know it as a peer
    assert dev.authorized == [
             @git_shell <> " ssh-ed25519 KEYCHECK",
             @git_shell <> " ssh-ed25519 KEYLOOP2"
           ]

    assert dev.known_hosts == ["10.0.0.2 ssh-ed25519 HOSTCHECK"]
    assert check.peers == ["10.0.0.3", "10.0.0.1"]
    assert "10.0.0.1 ssh-ed25519 HOSTDEV" in check.known_hosts
    assert loop2.peers == ["10.0.0.2", "10.0.0.1"]
    assert "10.0.0.1 ssh-ed25519 HOSTDEV" in loop2.known_hosts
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
  test "a row the fleet does not place keeps its own forward and gets no forward_hold", %{
    tmp_dir: dir
  } do
    {:ok, dev} = Fleet.derive(fleet(dir), "dev")
    row = %{"name" => "shop", "branch" => "main", "forward" => "git@github.com:o/s.git"}

    assert [^row] = Fleet.forward_rows(dev, [row])

    # SCR-001 of declare-every-forward-of-a-mirror-and-send-claims-to-the-primary: a fleet product's own forward is
    # replaced by the fleet's next holder (deployment/FR-2302).
    own = %{"name" => "lagrange", "branch" => "main", "forward" => "git@github.com:o/l.git"}

    assert [%{"forward" => "gate@10.0.0.2:/srv/git/lagrange.git", "forward_hold" => false}] =
             Fleet.forward_rows(dev, [own])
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

  @dual [
    %{
      name: "other",
      ssh: "dev1@10.0.0.6",
      role: :check,
      products: ["lagrange"],
      host_key: "ssh-ed25519 HOSTOTHER",
      fleet_key: "ssh-ed25519 KEYOTHER"
    },
    %{
      name: "self",
      ssh: "gate@10.0.0.5",
      role: [:loop, :check],
      products: ["lagrange", "resher"],
      host_key: "ssh-ed25519 HOSTSELF",
      fleet_key: "ssh-ed25519 KEYSELF"
    },
    %{
      name: "far",
      ssh: "loop@10.0.0.7",
      role: :loop,
      products: ["lagrange"],
      host_key: "ssh-ed25519 HOSTFAR",
      fleet_key: "ssh-ed25519 KEYFAR"
    }
  ]

  defp dual(dir, primary) do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{primary: primary, hosts: @dual}, limit: :infinity))
    {:ok, fleet} = Fleet.read(path)
    fleet
  end

  @tag scenario: "deployment/FR-2201/S1"
  test "a row of both roles routes to its own seats first, then the other check hosts",
       %{tmp_dir: dir} do
    fleet = dual(dir, "self")
    key = "/etc/lagrange/fleet.key"

    assert {:ok, me} = Fleet.derive(fleet, "self")
    assert me.primary

    assert me.check_hosts == [
             %{"host" => "gate@10.0.0.5", "repos" => ["lagrange", "resher"], "key" => key},
             %{"host" => "dev1@10.0.0.6", "repos" => ["lagrange"], "key" => key}
           ]

    assert seats(me.seats) == %{"lagrange" => ["self", "other"], "resher" => ["self"]}
    assert "10.0.0.5 ssh-ed25519 HOSTSELF" in me.known_hosts
    assert me.forwards == %{"lagrange" => "dev1@10.0.0.6:/srv/git/lagrange.git"}
    assert me.forward_holds == %{"lagrange" => false}

    assert {:ok, far} = Fleet.derive(fleet, "far")
    assert Enum.map(far.check_hosts, & &1["host"]) == ["dev1@10.0.0.6", "gate@10.0.0.5"]

    assert {:ok, other} = Fleet.derive(fleet, "other")
    assert other.check_hosts == [] and other.seats == nil
    assert "restrict ssh-ed25519 KEYSELF" in other.authorized
  end

  @tag scenario: "deployment/FR-2201/S2"
  test "a row of both roles admits its own key and its routers with restrict, a forwarder alone with git-shell",
       %{tmp_dir: dir} do
    fleet = dual(dir, "far")

    assert {:ok, me} = Fleet.derive(fleet, "self")

    assert me.authorized == [
             @git_shell <> " ssh-ed25519 KEYOTHER",
             "restrict ssh-ed25519 KEYSELF",
             "restrict ssh-ed25519 KEYFAR"
           ]

    assert me.targets == %{
             "lagrange" => %{
               "primary" => "loop@10.0.0.7:/srv/git/lagrange.git",
               "from" => ["other", "far"]
             }
           }
  end

  @tag scenario: "deployment/FR-2201/S5"
  test "a loop row's checks keep its routes to the check hosts it names", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")
    [other, me, far] = @dual
    hosts = [other, Map.put(me, :checks, ["self"]), Map.put(far, :checks, ["self"])]
    File.write!(path, inspect(%{primary: "self", hosts: hosts}, limit: :infinity))
    {:ok, fleet} = Fleet.read(path)

    assert {:ok, self} = Fleet.derive(fleet, "self")
    assert Enum.map(self.check_hosts, & &1["host"]) == ["gate@10.0.0.5"]
    assert seats(self.seats) == %{"lagrange" => ["self"], "resher" => ["self"]}

    assert {:ok, far} = Fleet.derive(fleet, "far")
    assert Enum.map(far.check_hosts, & &1["host"]) == ["gate@10.0.0.5"]

    assert {:ok, other} = Fleet.derive(fleet, "other")
    assert other.authorized == ["restrict ssh-ed25519 KEYSELF"]

    File.write!(path, inspect(%{hosts: [Map.put(me, :checks, "self")]}))
    assert {:error, message} = Fleet.read(path)
    assert message =~ ~s("self") and message =~ "checks"
  end

  @tag scenario: "deployment/FR-2201/S3"
  test "a role list outside the two roles is refused, naming the row", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")

    for role <- [[], [:loop, :serve]] do
      File.write!(path, inspect(%{hosts: [%{Enum.at(@dual, 1) | role: role}]}))
      assert {:error, message} = Fleet.read(path)
      assert message =~ ~s("self") and message =~ "role", message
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

  defp routing(ovf \\ %{}) do
    [
      hd(@hosts),
      Enum.at(@hosts, 1),
      Map.merge(
        %{
          name: "ovf",
          ssh: "gate@10.0.0.9",
          role: :check,
          products: ["lagrange", "resher"],
          host_key: "ssh-ed25519 HOSTOVF",
          fleet_key: "ssh-ed25519 KEYOVF",
          checks: ["check"]
        },
        ovf
      )
    ]
  end

  @tag scenario: "deployment/FR-2307/S1"
  test "a check-only host that routes to the CI host is its client", %{tmp_dir: dir} do
    fleet = fleet(dir, routing())

    assert {:ok, ci} = Fleet.derive(fleet, "check")
    assert {:ok, ovf} = Fleet.derive(fleet, "ovf")

    assert ci.authorized == [
             "restrict ssh-ed25519 KEYDEV",
             "restrict ssh-ed25519 KEYOVF"
           ]

    assert [%{"host" => "gate@10.0.0.2", "repos" => ["lagrange", "resher"]}] = ovf.check_hosts
    assert seats(ovf.seats) == %{"lagrange" => ["check"], "resher" => ["check"]}
  end

  @tag scenario: "deployment/FR-2307/S2"
  test "a routing row with no fleet key is refused", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")

    File.write!(
      path,
      inspect(%{hosts: List.update_at(routing(), 2, &Map.delete(&1, :fleet_key))})
    )

    assert {:error, message} = Fleet.read(path)
    assert message =~ ~s("ovf") and message =~ "mix host.fleet add", message
  end

  @tag scenario: "deployment/FR-2307/S2"
  test "a checks entry that is no check host is refused", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{hosts: routing(%{checks: ["dev"]})}))

    assert {:error, message} = Fleet.read(path)
    assert message =~ ~s("ovf") and message =~ ~s("dev") and message =~ "check host", message
  end

  @tag scenario: "deployment/FR-2307/S3"
  test "a check host without checks derives as before", %{tmp_dir: dir} do
    fleet = fleet(dir, List.update_at(routing(), 2, &Map.delete(&1, :checks)))

    assert {:ok, ci} = Fleet.derive(fleet, "check")
    assert {:ok, ovf} = Fleet.derive(fleet, "ovf")
    assert ci.authorized == ["restrict ssh-ed25519 KEYDEV"]
    assert ovf.check_hosts == []
    assert ovf.seats == nil
  end

  @tag scenario: "testing/FR-9184/S4"
  test "a fallback check row comes last among the seats and is marked", %{tmp_dir: dir} do
    spare = %{
      name: "spare",
      ssh: "gate@10.0.0.9",
      role: :check,
      products: ["lagrange"],
      fallback: true,
      host_key: "ssh-ed25519 HOSTSPARE",
      fleet_key: "ssh-ed25519 KEYSPARE"
    }

    [dev | rest] = @hosts
    assert {:ok, me} = Fleet.derive(fleet(dir, [dev, spare | rest]), "dev")

    assert seats(me.seats) == %{"lagrange" => ["check", "spare"], "resher" => ["check"]}
    {seats, _} = Code.eval_string(me.seats)
    assert [{"check", primary}, {"spare", fallback}] = :proplists.get_value("lagrange", seats)
    assert fallback[:fallback] == true and primary[:fallback] == nil
    assert List.last(me.check_hosts)["fallback"] == true
  end

  test "a fallback seat or gate client of a loop host is admitted with restrict, each key once",
       %{tmp_dir: dir} do
    spare = %{
      name: "spare",
      ssh: "gate@10.0.0.9",
      role: :check,
      products: ["lagrange"],
      fallback: true,
      fleet_key: "ssh-ed25519 KEYSPARE spare"
    }

    [dev | rest] = @hosts
    fleet = fleet(dir, [dev, spare | rest])

    assert {:ok, me} = Fleet.derive(fleet, "dev")
    assert "restrict ssh-ed25519 KEYSPARE spare" in me.authorized
    refute Enum.any?(me.authorized, &(&1 =~ "git-shell" and &1 =~ "KEYSPARE"))

    assert {:ok, me} = Fleet.derive(fleet, "dev", ["ssh-ed25519 KEYSPARE gate@130"])
    refute Enum.any?(me.authorized, &(&1 =~ "KEYSPARE"))
    assert Enum.uniq(me.authorized) == me.authorized
  end
end
