defmodule LagrangeHost.BackupsTenantRepoTest do
  @moduledoc """
  The tenant repository is never on the platform host (`deployment/FR-2227`). Runs the role's
  repository check under LocalPlay.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  describe "deployment/FR-2227/S1" do
    @describetag scenario: "deployment/FR-2227/S1"

    for repo <- [
          "/var/backups/tenants",
          "local:/var/backups/tenants",
          "sftp:tenantbackup@127.0.0.1:/repo",
          "sftp:tenantbackup@localhost:/repo",
          "sftp:tenantbackup@platform-host:/repo",
          "sftp:tenantbackup@130.17.18.224:/repo",
          "sftp:tenantbackup@10.0.0.5:/repo"
        ] do
      test "#{repo} is refused", %{tmp_dir: dir} do
        {out, status} = check(dir, unquote(repo))

        assert status != 0, out
        assert out =~ "lagrange_tenant_backup_repo", out
      end
    end
  end

  describe "deployment/FR-2227/S2" do
    @describetag scenario: "deployment/FR-2227/S2"

    test "an sftp repository on another host passes", %{tmp_dir: dir} do
      {out, status} = check(dir, "sftp:tenantbackup@217.194.148.240:/repo")

      assert status == 0, out
    end
  end

  defp check(dir, repo) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "platform-host",
          gather_facts: false,
          vars: %{
            "lagrange_tenant_backup_repo" => repo,
            "ansible_host" => "130.17.18.224",
            "ansible_all_ipv4_addresses" => ["130.17.18.224", "10.0.0.5"]
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "backups",
                "tasks_from" => "tenant_repo.yml"
              }
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i platform-host, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}
      ]
    )
  end
end
