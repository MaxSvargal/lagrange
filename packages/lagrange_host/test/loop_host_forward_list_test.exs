# protects: a mirror's post-receive forwards to the fleet's next holder of its product alone, a row's own forward URL
# included, and the converge prints each mirror's list and names a forward it removed (deployment/FR-2302/S1, S2)
defmodule LagrangeHost.LoopHostForwardListTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase

  alias LagrangeHost.Fleet

  @next "ci@10.0.0.2"
  @old "dev1@130.17.17.61:/srv/git/p.git"

  defp row(name, ssh, role),
    do: %{name: name, ssh: ssh, role: role, products: ["p"], fleet_key: "ssh-ed25519 K"}

  defp derived(dir) do
    path = Path.join(dir, "fleet.exs")
    hosts = [row("a", "git@10.0.0.1", :loop), row("b", @next, :check)]
    File.write!(path, inspect(%{primary: "a", hosts: hosts}, limit: :infinity))
    {:ok, fleet} = Fleet.read(path)
    {:ok, derived} = Fleet.derive(fleet, "a")
    derived
  end

  defp converge(dir, repos) do
    vars = %{
      "lagrange_loop_group" => group(),
      "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
      "lagrange_loop_mirror_owner" => user(),
      "lagrange_loop_mirror_root_group" => group(),
      "lagrange_loop_repos" => repos,
      "lagrange_loop_check_hosts" => []
    }

    assert {out, 0} = play(dir, vars, ~w(mirrors.yml), [])
    out
  end

  defp forwards(dir) do
    hook = Path.join(dir, "srv/git/p.git/hooks/post-receive")

    for line <- String.split(File.read!(hook), "\n"),
        String.starts_with?(line, "forward "),
        do: line
  end

  @tag scenario: "deployment/FR-2302/S1"
  test "the primary forwards to the next holder of the fleet and to no other host even with an own row URL",
       %{tmp_dir: dir} do
    derived = derived(dir)
    expected = ["forward #{@next}:/srv/git/p.git /etc/lagrange/fleet.key 0 a"]

    for row <- [
          %{"name" => "p", "branch" => "main"},
          %{"name" => "p", "branch" => "main", "forward" => @old, "forward_key" => "/k"}
        ] do
      out = converge(dir, Fleet.forward_rows(derived, [row]))
      assert forwards(dir) == expected, out
      assert out =~ "mirror p: forwards to #{@next}:/srv/git/p.git", out
    end
  end

  @tag scenario: "deployment/FR-2302/S2"
  test "a forward the fleet does not name is removed from the hook and the converge names it",
       %{tmp_dir: dir} do
    key = Path.join(dir, "keys/forward")

    out =
      converge(dir, [
        %{"name" => "p", "branch" => "main", "forward" => @old, "forward_key" => key}
      ])

    assert ["forward #{@old} " <> _] = forwards(dir), out

    out = converge(dir, Fleet.forward_rows(derived(dir), [%{"name" => "p", "branch" => "main"}]))

    refute Enum.any?(forwards(dir), &(&1 =~ @old)), out
    assert out =~ "mirror p: forward to #{@old} removed", out
  end
end
