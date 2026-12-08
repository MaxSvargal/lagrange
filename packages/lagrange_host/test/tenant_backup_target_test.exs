defmodule LagrangeHost.TenantBackupTargetTest do
  @moduledoc """
  The backup host holds the tenant repository behind a sftp-only account and a size cap
  (`deployment/FR-2229`). The privileged steps (the account, the image and its mount) are skipped
  by tag; the rest of the role runs under LocalPlay.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @role Path.join(LagrangeHost.package_roles(), "tenant_backup_target")
  @key "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDemoKeyDemoKeyDemoKeyDemoKeyDemoKeyDemoKey1 axonn-tenant-backup"

  defp user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()

  defp converge(dir, free_gb, extra \\ %{}) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(
      Path.join(bin, "df"),
      "#!/bin/sh\nprintf 'Avail\\n %sG\\n' #{free_gb}\n"
    )

    File.chmod!(Path.join(bin, "df"), 0o755)
    File.mkdir_p!(Path.join(dir, "etc"))

    vars =
      Map.merge(
        %{
          "lagrange_tenant_backup_pubkey" => @key,
          "lagrange_tenant_backup_image" => Path.join(dir, "tenant-backup.img"),
          "lagrange_tenant_backup_keys" => Path.join(dir, "etc/authorized_keys"),
          "lagrange_tenant_backup_sshd_dropin" => Path.join(dir, "etc/tenant-backup.conf"),
          "lagrange_tenant_backup_file_owner" => user(),
          "lagrange_tenant_backup_reload" => false
        },
        extra
      )

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: vars,
          tasks: [%{"ansible.builtin.include_role" => %{"name" => "tenant_backup_target"}}]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local
         --skip-tags tenant_backup_system play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp expression(dir, text, vars \\ []) do
    File.write!(Path.join(dir, "expr.j2"), text)
    dest = Path.join(dir, "expr.out")

    {out, status} =
      System.cmd(
        @render,
        [Path.join(dir, "expr.j2"), dest, "@#{@role}/defaults/main.yml"] ++ vars,
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  describe "deployment/FR-2229/S1" do
    @describetag scenario: "deployment/FR-2229/S1"

    test "sshd's drop-in confines the account to internal-sftp in a chroot with the one key file",
         %{tmp_dir: dir} do
      conf = File.read!(Path.join(@role, "templates/sshd.conf.j2"))
      File.write!(Path.join(dir, "sshd.j2"), conf)

      {out, 0} =
        System.cmd(
          @render,
          [Path.join(dir, "sshd.j2"), Path.join(dir, "sshd.out"), "@#{@role}/defaults/main.yml"],
          stderr_to_stdout: true
        )

      rendered = File.read!(Path.join(dir, "sshd.out"))
      assert out =~ "CHANGED" or out =~ "SUCCESS", out
      assert rendered =~ "Match User tenantbackup"
      assert rendered =~ "ForceCommand internal-sftp"
      assert rendered =~ "ChrootDirectory /srv/tenant-backup"
      assert rendered =~ "AuthorizedKeysFile /etc/ssh/tenant-backup.authorized_keys"
      assert rendered =~ "AllowTcpForwarding no"
      assert rendered =~ "PermitTTY no"
    end

    test "the image has the cap's size", %{tmp_dir: dir} do
      assert expression(dir, "{{ lagrange_tenant_backup_img.size_gb }}") == "10"

      assert expression(dir, "{{ lagrange_tenant_backup_img.size_gb }}", [
               "lagrange_tenant_backup_cap_gb=3"
             ]) == "3"

      assert expression(dir, "{{ lagrange_tenant_backup_img.root }}") == "/srv/tenant-backup"
    end

    test "the account's key file holds the key alone and a second converge changes nothing",
         %{tmp_dir: dir} do
      {out, 0} = converge(dir, 100)
      assert File.read!(Path.join(dir, "etc/authorized_keys")) == "restrict #{@key}\n", out
      assert File.exists?(Path.join(dir, "etc/tenant-backup.conf"))

      {again, 0} = converge(dir, 100)
      assert again =~ "changed=0", again
    end

    test "without a key the role makes nothing and says so", %{tmp_dir: dir} do
      {out, 0} = converge(dir, 100, %{"lagrange_tenant_backup_pubkey" => ""})

      assert out =~ "lagrange_tenant_backup_pubkey is not set", out
      refute File.exists?(Path.join(dir, "etc/authorized_keys"))
    end
  end

  describe "deployment/FR-2229/S2" do
    @describetag scenario: "deployment/FR-2229/S2"

    test "below the cap plus the floor the role fails naming both and makes nothing",
         %{tmp_dir: dir} do
      {out, status} = converge(dir, 12)

      assert status != 0, out
      assert out =~ "12 GB free is below the cap of 10 GB plus the floor of 5 GB", out
      refute File.exists?(Path.join(dir, "etc/authorized_keys"))
      refute File.exists?(Path.join(dir, "etc/tenant-backup.conf"))
      refute File.exists?(Path.join(dir, "tenant-backup.img"))
    end

    test "an image that exists is not refused for space", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "tenant-backup.img"), "")
      {out, 0} = converge(dir, 1)

      refute out =~ "GB free is below", out
    end
  end
end
