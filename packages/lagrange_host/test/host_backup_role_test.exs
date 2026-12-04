# protects: the host_backup role installs the daily backup with its key made once and printed, from host variables only, and installs nothing without a target (deployment/FR-2026/S1, S2)
defmodule LagrangeHost.HostBackupRoleTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()

  defp converge(dir, target) do
    File.mkdir_p!(Path.join(dir, "units"))

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_host_backup_target" => target,
            "lagrange_host_backup_key" => Path.join(dir, "etc/host-backup.key"),
            "lagrange_host_backup_bin" => Path.join(dir, "lagrange-host-backup"),
            "lagrange_host_backup_env" => Path.join(dir, "host-backup.env"),
            "lagrange_host_backup_units" => Path.join(dir, "units"),
            "lagrange_host_backup_file_owner" => user(),
            "lagrange_host_backup_start" => false,
            "lagrange_loop_mirror_root" => "/srv/git"
          },
          tasks: [%{"ansible.builtin.include_role" => %{"name" => "host_backup"}}]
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

  describe "deployment/FR-2026/S1" do
    @describetag scenario: "deployment/FR-2026/S1"

    test "a target installs the script, its settings and a daily timer, and prints the key to authorize",
         %{tmp_dir: dir} do
      target = "loop@217.194.148.240:/srv/backup/130"
      {out, 0} = converge(dir, target)

      pub = File.read!(Path.join(dir, "etc/host-backup.key.pub")) |> String.trim()
      assert out =~ "loop@217.194.148.240 must hold this key", out
      assert String.replace(out, ~r/\s+/, " ") =~ pub

      env = File.read!(Path.join(dir, "host-backup.env"))
      assert env =~ "LAGRANGE_HOST_BACKUP_TARGET=#{target}\n"
      assert env =~ "LAGRANGE_HOST_BACKUP_KEY=#{dir}/etc/host-backup.key\n"
      assert env =~ "LAGRANGE_HOST_BACKUP_MIRRORS=/srv/git\n"
      assert env =~ "LAGRANGE_HOST_BACKUP_KEEP=7\n"

      assert File.read!(Path.join(dir, "units/lagrange-host-backup.timer")) =~
               ~r/^OnCalendar=\*-\*-\* 03:30:00$/m

      service = File.read!(Path.join(dir, "units/lagrange-host-backup.service"))
      assert service =~ "EnvironmentFile=#{dir}/host-backup.env\n"
      assert service =~ "ExecStart=#{dir}/lagrange-host-backup\n"
      assert File.stat!(Path.join(dir, "lagrange-host-backup")).mode |> Bitwise.band(0o111) != 0

      {out, 0} = converge(dir, target)
      assert out =~ "changed=0", out
      assert File.read!(Path.join(dir, "etc/host-backup.key.pub")) |> String.trim() == pub
    end
  end

  describe "deployment/FR-2026/S2" do
    @describetag scenario: "deployment/FR-2026/S2"

    test "no target installs nothing and says which variable to set", %{tmp_dir: dir} do
      {out, 0} = converge(dir, "")

      assert out =~ "lagrange_host_backup_target is not set", out
      refute File.exists?(Path.join(dir, "lagrange-host-backup"))
      refute File.exists?(Path.join(dir, "etc/host-backup.key"))
      assert File.ls!(Path.join(dir, "units")) == []
    end
  end
end
