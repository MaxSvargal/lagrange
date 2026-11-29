# protects: `mix host.fleet seats` writes the workstation's seats file naming each check host for each product it holds, and no loop host (deployment/FR-484/S1)
defmodule LagrangeHost.HostFleetSeatsTest do
  # Sync: env -- the task reads XDG_CONFIG_HOME
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "deployment/FR-484/S1"
  test "the workstation's seats are the fleet's check hosts", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")

    File.write!(
      path,
      inspect(%{
        hosts: [
          %{name: "dev", ssh: "dev1@10.0.0.1", role: :loop, products: ["lagrange"]},
          %{name: "a", ssh: "gate@10.0.0.2", role: :check, products: ["lagrange", "resher"]},
          %{name: "b", ssh: "gate@10.0.0.3", role: :check, products: ["lagrange"]}
        ]
      })
    )

    home = Path.join(dir, "config")
    previous = System.get_env("XDG_CONFIG_HOME")
    System.put_env("XDG_CONFIG_HOME", home)

    on_exit(fn ->
      if previous,
        do: System.put_env("XDG_CONFIG_HOME", previous),
        else: System.delete_env("XDG_CONFIG_HOME")
    end)

    capture_io(fn -> Mix.Tasks.Host.Fleet.run(["seats", "--fleet", path]) end)

    {seats, _} = Code.eval_file(Path.join(home, "lagrange/heavy-seats.exs"))
    names = for {repo, list} <- seats, into: %{}, do: {repo, for({name, _} <- list, do: name)}

    assert names == %{"lagrange" => ["a", "b"], "resher" => ["a"]}

    {"lagrange", [{"a", opts} | _]} = List.keyfind(seats, "lagrange", 0)
    assert opts[:host] == "gate@10.0.0.2"
    assert opts[:remote] == "gate@10.0.0.2:/srv/git/lagrange.git"
  end
end
