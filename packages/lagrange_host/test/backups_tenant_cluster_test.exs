defmodule LagrangeHost.BackupsTenantClusterTest do
  @moduledoc """
  The tenants cluster is in no backup that lands on the platform host
  (`deployment/FR-2228/S1`, `S2`): no stanza, timer, WAL check, drill or restore entry, and no
  archiving, while the platform cluster keeps all of them.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()

  @tenants ~s({"lagrange_db_extra_clusters": [{"name": "tenants", "port": 5433, "role": "tenant", "shared_mb": 128, "cache_mb": 256, "work_mb": 8, "max_conn": 100}]})

  @secrets ~s({"lagrange_backup_secret_values": {"BACKUP_ACCESS_KEY_ID": "k", "BACKUP_SECRET_ACCESS_KEY": "s", "PGBACKREST_CIPHER_PASS": "p"}})

  describe "deployment/FR-2228/S1" do
    @describetag scenario: "deployment/FR-2228/S1"

    test "no timer is installed for the tenants cluster", ctx do
      names =
        expression(ctx, "{{ lagrange_backup_own_units | map(attribute='name') | join(' ') }}")

      assert names =~ "platform-full platform-diff"
      refute names =~ "tenants-"
    end

    test "pgbackrest.conf holds the platform stanza alone", ctx do
      conf = render(ctx, "pgbackrest.conf.j2", [@secrets])

      assert conf =~ ~r/^\[platform\]$/m
      refute conf =~ "[tenants]"
      refute conf =~ "5433"
    end

    for template <- ~w(product-wal-archive-check.j2 product-restore.j2 product-restore-drill.j2) do
      test "#{template} names the platform cluster and not the tenants one", ctx do
        out = render(ctx, unquote(template), ["lagrange_host_ledger=#{ctx.tmp_dir}/host.json"])

        assert out =~ "platform"

        for gone <- [
              "5433",
              "18-tenants",
              "stanza=tenants",
              ~S("tenants":),
              "wal-archive-tenants"
            ],
            do: refute(out =~ gone, gone)
      end
    end
  end

  describe "deployment/FR-2228/S2" do
    @describetag scenario: "deployment/FR-2228/S2"

    @platform ~s({"lagrange_dbc": {"name": "platform", "role": "platform", "port": 5432, "shared_mb": 256, "cache_mb": 768, "work_mb": 8, "max_conn": 100}})
    @tenant ~s({"lagrange_dbc": {"name": "tenants", "role": "tenant", "port": 5433, "shared_mb": 128, "cache_mb": 256, "work_mb": 8, "max_conn": 100}})

    test "a tenant cluster does not archive and the platform cluster does", ctx do
      platform =
        render(ctx, "cluster.conf.j2", [@platform, "lagrange_backups_enabled=true"],
          role: "databases"
        )

      tenant =
        render(ctx, "cluster.conf.j2", [@tenant, "lagrange_backups_enabled=true"],
          role: "databases"
        )

      assert platform =~ ~r/^archive_mode = on$/m
      assert platform =~ ~r/^archive_command = 'pgbackrest --stanza=platform archive-push %p'$/m
      refute tenant =~ "archive_mode"
      refute tenant =~ "archive_command"
      assert tenant =~ ~r/^wal_compression = zstd$/m
    end
  end

  defp expression(ctx, text) do
    File.write!(Path.join(ctx.tmp_dir, "expr.j2"), text)
    render(ctx, Path.join(ctx.tmp_dir, "expr.j2"), [], role: nil)
  end

  defp render(ctx, template, vars, opts \\ []) do
    role = Keyword.get(opts, :role, "backups")
    src = if role, do: Path.join("#{@roles}/#{role}/templates", template), else: template
    dest = Path.join(ctx.tmp_dir, "out-#{System.unique_integer([:positive])}")

    defaults =
      for r <- ~w(platform storage databases backups), do: "@#{@roles}/#{r}/defaults/main.yml"

    known = [
      "lagrange_product=demo",
      "lagrange_pg_version=18",
      "lagrange_total_mb=4096",
      "lagrange_db_socket=/run/postgresql",
      ~s({"lagrange_host_products": [{"name": "demo"}]}),
      ~s({"lagrange_products": [{"name": "demo"}]}),
      @tenants
    ]

    {out, status} =
      System.cmd(@render, [src, dest] ++ defaults ++ known ++ vars,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end
end
