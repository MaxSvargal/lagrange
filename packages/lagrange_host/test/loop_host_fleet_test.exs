# protects: a loop host with fleet values keeps its fleet key, its authorized block beside a person's key, its peers' host keys, its ssh config sharing one connection per account and peer and its seats file, and a second converge changes nothing (deployment/FR-480/S1)
defmodule LagrangeHost.LoopHostFleetTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()
  defp user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()

  # Plays the role's task files `files` in order, as `tasks/main.yml` does.
  defp converge(dir, fleet, files \\ ["fleet.yml"], unshared \\ ["lagrange-egress-tunnel"]) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_loop_group" => group(),
            "lagrange_loop_mirror_owner" => user(),
            "lagrange_loop_key_owner" => user(),
            "lagrange_loop_owner" => %{"name" => user()},
            "lagrange_fleet" => fleet,
            "lagrange_fleet_key" => Path.join(dir, "etc/lagrange/fleet.key"),
            "lagrange_fleet_authorized_keys" => Path.join(dir, "home/.ssh/authorized_keys"),
            "lagrange_fleet_known_hosts" => Path.join(dir, "etc/ssh/ssh_known_hosts"),
            "lagrange_fleet_ssh_config" =>
              Path.join(dir, "etc/ssh/ssh_config.d/lagrange-fleet.conf"),
            "lagrange_fleet_seats" => Path.join(dir, "etc/lagrange/heavy-seats.exs"),
            "lagrange_fleet_unshared_accounts" => unshared,
            "lagrange_loop_mirror_root_group" => group(),
            "lagrange_loop_check_hosts" => [],
            "lagrange_loop_check_host_key" => Path.join(dir, "etc/lagrange/check-host.key"),
            "lagrange_loop_heavy_seats" => Path.join(dir, "etc/lagrange/heavy-seats.exs")
          },
          tasks:
            for file <- files do
              %{
                "ansible.builtin.include_role" => %{
                  "name" => "loop_host",
                  "tasks_from" => file
                }
              }
            end
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}
      ]
    )
  end

  @tag scenario: "deployment/FR-480/S1"
  test "the links are installed once", %{tmp_dir: dir} do
    authorized = Path.join(dir, "home/.ssh/authorized_keys")
    File.mkdir_p!(Path.dirname(authorized))
    File.write!(authorized, "ssh-ed25519 PERSON person@laptop\n")

    seats =
      ~s([{"lagrange", [{"check", [host: "gate@10.0.0.2", remote: "gate@10.0.0.2:/srv/git/lagrange.git"]}]}]\n)

    fleet = %{
      "authorized" => ["restrict ssh-ed25519 KEYLOOP2"],
      "peers" => ["10.0.0.2"],
      "known_hosts" => ["10.0.0.2 ssh-ed25519 HOSTCHECK"],
      "seats" => seats,
      "forwards" => %{}
    }

    assert {out, 0} = converge(dir, fleet)
    assert {again, 0} = converge(dir, fleet), out
    assert again =~ ~r/changed=0/, again

    key = Path.join(dir, "etc/lagrange/fleet.key")
    assert File.read!(key) =~ "PRIVATE KEY"
    assert File.read!(key <> ".pub") =~ "ssh-ed25519 "
    assert Bitwise.band(File.stat!(key).mode, 0o777) == 0o640

    keys = File.read!(authorized)
    assert keys =~ "ssh-ed25519 PERSON person@laptop"
    assert keys =~ "restrict ssh-ed25519 KEYLOOP2"

    assert File.read!(Path.join(dir, "etc/ssh/ssh_known_hosts")) =~
             "10.0.0.2 ssh-ed25519 HOSTCHECK"

    config = File.read!(Path.join(dir, "etc/ssh/ssh_config.d/lagrange-fleet.conf"))
    assert config =~ ~r/^Host 10\.0\.0\.2$/m
    assert config =~ "IdentityFile #{key}"
    assert config =~ ~s(Match host 10.0.0.2 exec "test -w %d/.ssh"\n  ControlMaster auto\n)
    assert config =~ "ControlPath %d/.ssh/lagrange-%C\n  ControlPersist 10m\n"

    assert File.read!(Path.join(dir, "etc/lagrange/heavy-seats.exs")) == seats
  end

  # On 2026-12-30 the shared connection sent the egress tunnel's only `ssh -N` into the background: it
  # exited 0, systemd restarted it 400 times, and every loop and lane of the host lost the model.
  @tag scenario: "deployment/FR-480/S1"
  test "the account of a tunnel shares no connection, every other account does", %{tmp_dir: dir} do
    fleet = %{
      "authorized" => [],
      "peers" => ["10.0.0.2"],
      "known_hosts" => [],
      "seats" => nil,
      "forwards" => %{}
    }

    assert {out, 0} = converge(dir, fleet, ["fleet.yml"], [user()])
    assert options(dir)["controlmaster"] == "false", out
    refute Map.has_key?(options(dir), "controlpath")

    assert {out, 0} = converge(dir, fleet)
    assert options(dir)["controlmaster"] == "auto", out
  end

  # What ssh itself reads for the peer, the account's `.ssh` taken as writable.
  defp options(dir) do
    file = Path.join(dir, "etc/ssh/ssh_config.d/lagrange-fleet.conf")
    File.write!(file, String.replace(File.read!(file), "test -w %d/.ssh", "true"))
    {out, 0} = System.cmd("ssh", ["-G", "-F", file, "10.0.0.2"])

    for line <- String.split(out, "\n", trim: true), into: %{} do
      [name | value] = String.split(line, " ", parts: 2)
      {name, Enum.join(value)}
    end
  end

  # The role's check-host tasks run after the fleet's and share the seats
  # file's path: with a fleet they must keep the file the fleet wrote, or every
  # converge writes it and removes it again (130.17.17.61, 2026-11-21).
  @tag scenario: "deployment/FR-480/S1"
  test "the check-host tasks after the fleet's keep its seats file", %{tmp_dir: dir} do
    seats =
      ~s([{"lagrange", [{"check", [host: "gate@10.0.0.2", remote: "gate@10.0.0.2:/srv/git/lagrange.git"]}]}]\n)

    fleet = %{
      "authorized" => [],
      "peers" => ["10.0.0.2"],
      "known_hosts" => [],
      "seats" => seats,
      "forwards" => %{}
    }

    files = ["fleet.yml", "check_hosts.yml"]
    assert {out, 0} = converge(dir, fleet, files)
    assert File.read!(Path.join(dir, "etc/lagrange/heavy-seats.exs")) == seats, out
    assert {again, 0} = converge(dir, fleet, files), out
    assert again =~ ~r/changed=0/, again
    assert File.read!(Path.join(dir, "etc/lagrange/heavy-seats.exs")) == seats

    assert {_, 0} = converge(dir, Map.put(fleet, "seats", nil), files)
    refute File.exists?(Path.join(dir, "etc/lagrange/heavy-seats.exs"))
  end
end
