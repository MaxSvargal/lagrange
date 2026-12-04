# protects: a pool user's own sudoers file holds lagrange-as as each existing target and nothing else, is rewritten whole and checked by visudo, and is absent with no target (deployment/FR-571/S1); a blanket line in another sudoers file and membership of group sudo are reported with warn: lines, the converge passes and no other file changes (deployment/FR-571/S2)
defmodule LagrangeHost.LoopHostPoolSudoersTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @blanket "dev2 ALL=(ALL:ALL) NOPASSWD: ALL\n"

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  # `getent` knows dev1 and dev2, and group sudo holds `STUB_SUDO`; visudo logs the file it checks.
  defp host(dir, sudo_members) do
    bin = Path.join(dir, "bin")
    sudoers = Path.join(dir, "sudoers.d")
    File.mkdir_p!(bin)
    File.mkdir_p!(sudoers)

    stub(bin, "getent", """
    case "$1 $2" in
      "passwd dev1"|"passwd dev2") echo "$2:x:1000:1000::/home/$2:/bin/sh" ;;
      "group sudo") echo "sudo:x:27:#{Enum.join(sudo_members, ",")}" ;;
      *) exit 2 ;;
    esac
    """)

    stub(bin, "visudo", ~s(echo "$*" >> "#{dir}/visudo.log"\n))
    %{dir: dir, sudoers: sudoers, as: Path.join(bin, "lagrange-as")}
  end

  defp converge(host, targets) do
    play(
      host.dir,
      %{
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_loop_pool_users" => ["dev2"],
        "lagrange_loop_pool_sudo_targets" => targets,
        "lagrange_loop_pool_sudoers_dir" => host.sudoers,
        "lagrange_loop_as" => host.as,
        "lagrange_loop_prepush_owner" => user()
      },
      ["pool_sudoers.yml"],
      []
    )
  end

  defp own(host), do: Path.join(host.sudoers, "lagrange-loop-turn-dev2")

  defp rules(path),
    do: path |> File.read!() |> String.split("\n", trim: true) |> Enum.reject(&(&1 =~ ~r/^#/))

  defp warns(out), do: Regex.scan(~r/warn: [^"\n]*/, out) |> List.flatten()

  describe "deployment/FR-571/S1" do
    @describetag scenario: "deployment/FR-571/S1"

    test "the pool user's file holds only lagrange-as as its existing targets", %{tmp_dir: dir} do
      host = host(dir, [])
      File.write!(own(host), @blanket)

      {out, 0} = converge(host, ["dev1", "ghost"])

      assert rules(own(host)) == ["dev2 ALL=(root) NOPASSWD: #{host.as} dev1 *"], out
      refute File.read!(own(host)) =~ "NOPASSWD: ALL"
      assert File.read!(Path.join(dir, "visudo.log")) =~ "-cf"
    end

    test "with no target the pool user's file is absent", %{tmp_dir: dir} do
      host = host(dir, [])
      File.write!(own(host), @blanket)

      {out, 0} = converge(host, [])

      refute File.exists?(own(host)), out
    end
  end

  describe "deployment/FR-571/S2" do
    @describetag scenario: "deployment/FR-571/S2"

    test "a blanket line elsewhere and group sudo are reported, not edited", %{tmp_dir: dir} do
      host = host(dir, ["admin", "dev2"])
      other = Path.join(host.sudoers, "90-cloud-init-users")
      File.write!(other, "# by hand\n" <> @blanket)
      before = File.stat!(other)

      {out, 0} = converge(host, [])

      assert [line, group] = warns(out), out
      assert line =~ "pool user dev2 holds every command in #{other}:2:"
      assert group =~ "pool user dev2 is a member of group sudo"
      assert File.read!(other) == "# by hand\n" <> @blanket
      assert File.stat!(other).mtime == before.mtime
      assert File.ls!(host.sudoers) == ["90-cloud-init-users"]
    end

    test "a pool user with no blanket rule and outside group sudo is not reported", %{
      tmp_dir: dir
    } do
      host = host(dir, ["admin"])
      File.write!(Path.join(host.sudoers, "90-other"), "admin ALL=(ALL:ALL) ALL\n")

      {out, 0} = converge(host, [])

      assert warns(out) == [], out
    end
  end
end
