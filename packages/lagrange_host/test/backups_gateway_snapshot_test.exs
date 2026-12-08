defmodule LagrangeHost.BackupsGatewaySnapshotTest do
  @moduledoc "`sandbox/FR-1562/S1`: a home gateway's file snapshot, rendered by the `backups` role."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @templates Path.join(@roles, "backups/templates")
  @snapshot_unit ~S<{"item": "{{ [lagrange_backup_units | selectattr('name', 'eq', 'files-snapshot') | first, 'timer'] }}"}>
  @gateway_unit ~S<{"item": "{{ [lagrange_backup_gateway_units | first, 'timer'] }}"}>

  defp render(dir, template, name, vars) do
    dest = Path.join(dir, name)

    defaults =
      for role <- ~w(platform storage backups), do: "@#{@roles}/#{role}/defaults/main.yml"

    {out, status} =
      System.cmd(@render, [Path.join(@templates, template), dest] ++ defaults ++ vars,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  describe "sandbox/FR-1562/S1" do
    @describetag scenario: "sandbox/FR-1562/S1"

    @tag subject: "sandbox/FR-1562/S1"
    test "the gateway snapshots its tenants root on its own filesystem, tagged with its name, on its own schedule",
         %{tmp_dir: dir} do
      gateway = [
        "lagrange_product=acme",
        "lagrange_backup_tenant_root=/var/lib/acme/tenants",
        "lagrange_backup_files_tag=acme-gw2"
      ]

      script = render(dir, "product-files-snapshot.j2", "snapshot", gateway)

      assert [backup] = Regex.scan(~r/^exec restic .* backup .*$/m, script) |> List.flatten()
      assert backup =~ ~r/ backup( --[\w-]+(?: [\w-]+)?)* \/var\/lib\/acme\/tenants$/
      assert backup =~ " --one-file-system"
      assert backup =~ " --tag acme-gw2 "

      gateway_timer =
        render(dir, "product-backup-unit.timer.j2", "gateway.timer", gateway ++ [@gateway_unit])

      platform_timer =
        render(dir, "product-backup-unit.timer.j2", "platform.timer", [
          "lagrange_product=acme",
          @snapshot_unit
        ])

      assert gateway_timer =~ "OnCalendar=*-*-* *:45:00 UTC"
      assert platform_timer =~ "OnCalendar=*-*-* *:30:00 UTC"
    end

    @tag subject: "sandbox/FR-1562/S1"
    test "the gateway's restic environment names its own repository, with S3 keys only for an S3 one",
         %{tmp_dir: dir} do
      secrets =
        ~S<{"lagrange_backup_secret_values": {"RESTIC_PASSWORD": "pw", "BACKUP_ACCESS_KEY_ID": "id", "BACKUP_SECRET_ACCESS_KEY": "key"}}>

      s3 =
        render(dir, "restic-gateway.env.j2", "s3.env", [
          "lagrange_product=acme",
          "lagrange_backup_gateway_repository=s3:https://s3.example.net/acme-gw2/files",
          secrets
        ])

      assert s3 =~ ~r/^RESTIC_REPOSITORY=s3:https:\/\/s3\.example\.net\/acme-gw2\/files$/m
      assert s3 =~ ~r/^AWS_ACCESS_KEY_ID=id$/m

      sftp =
        render(dir, "restic-gateway.env.j2", "sftp.env", [
          "lagrange_product=acme",
          "lagrange_backup_gateway_repository=sftp:backup@vault.example.net:/srv/restic/acme-gw2",
          secrets
        ])

      assert sftp =~
               ~r/^RESTIC_REPOSITORY=sftp:backup@vault\.example\.net:\/srv\/restic\/acme-gw2$/m

      refute sftp =~ "AWS_"
    end

    @tag subject: "sandbox/FR-1562/S1"
    test "a repository on the platform host is refused, one elsewhere is not", %{tmp_dir: dir} do
      template = Path.join(dir, "on_platform.j2")
      File.write!(template, "{{ lagrange_backup_repository_on_platform | bool }}")

      platform =
        ~S<{"lagrange_backup_platform_addresses": ["axonn-prod", "203.0.113.7", "10.77.0.1"]}>

      on_platform? = fn repository ->
        dest = Path.join(dir, "on_platform.out")

        {out, status} =
          System.cmd(
            @render,
            [template, dest, "@#{@roles}/backups/defaults/main.yml", "lagrange_product=acme"] ++
              [platform, "lagrange_backup_gateway_repository=#{repository}"],
            env: [{"LAGRANGE_PRODUCT", nil}],
            stderr_to_stdout: true
          )

        assert status == 0, out
        File.read!(dest) == "True"
      end

      assert on_platform?.("s3:http://10.77.0.1:9000/acme-backups/files")
      assert on_platform?.("s3:https://203.0.113.7/acme-gw2")
      assert on_platform?.("sftp:restic@AXONN-PROD:/srv/restic")
      assert on_platform?.("rest:http://localhost:8000/")
      refute on_platform?.("s3:https://s3.example.net/acme-gw2/files")
      refute on_platform?.("sftp:backup@vault.example.net:/srv/restic/acme-gw2")

      tasks = File.read!(Path.join(@roles, "backups/tasks/gateway.yml"))
      assert tasks =~ "that: not (lagrange_backup_repository_on_platform | bool)"
    end

    @tag subject: "sandbox/FR-1562/S1"
    test "a gateway with no repository of its own renders no snapshot unit and warns" do
      tasks =
        Path.expand("../../lagrange_hosting/priv/ansible/roles/gateway/tasks/main.yml", __DIR__)
        |> YamlElixir.read_from_file!()

      include =
        Enum.find(
          tasks,
          &(get_in(&1, ["ansible.builtin.include_role", "tasks_from"]) == "gateway")
        )

      warning = Enum.find(tasks, &(&1["name"] =~ "names no repository of its own"))

      assert include["when"] =~ "lagrange_backup_gateway_repository | default('') | length > 0"
      refute Map.has_key?(include["vars"], "lagrange_backup_s3_endpoint")
      assert warning["when"] =~ "lagrange_backup_gateway_repository | default('') | length == 0"
      assert warning["ansible.builtin.debug"]["msg"] =~ "WARNING"
    end
  end
end
