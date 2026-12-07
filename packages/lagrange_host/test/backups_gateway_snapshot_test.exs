defmodule LagrangeHost.BackupsGatewaySnapshotTest do
  @moduledoc "`sandbox/FR-1562/S1`: a home gateway's file snapshot, rendered by the `backups` role."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @templates Path.join(@roles, "backups/templates")
  @snapshot_unit ~S<{"item": "{{ [lagrange_backup_units | selectattr('name', 'eq', 'files-snapshot') | first, 'timer'] }}"}>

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
    test "the gateway snapshots its tenants root on its own filesystem, tagged with its name, on the platform's schedule",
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
        render(dir, "product-backup-unit.timer.j2", "gateway.timer", gateway ++ [@snapshot_unit])

      platform_timer =
        render(dir, "product-backup-unit.timer.j2", "platform.timer", [
          "lagrange_product=acme",
          @snapshot_unit
        ])

      assert gateway_timer =~ "OnCalendar=*-*-* *:30:00 UTC"
      assert gateway_timer == platform_timer
    end
  end
end
