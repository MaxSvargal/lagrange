defmodule LagrangeHost.BackupsSizeTest do
  @moduledoc "A backed-up cluster archives compressed WAL and backs up changed blocks (`deployment/FR-2218`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()

  @cluster ~s({"lagrange_dbc": {"name": "platform", "role": "platform", "port": 5432, "shared_mb": 256, "cache_mb": 768, "work_mb": 8, "max_conn": 100}})

  test "deployment/FR-2218/S1 a cluster with backups compresses its WAL", ctx do
    on = render(ctx, "databases", "cluster.conf.j2", [@cluster, "lagrange_backups_enabled=true"])

    off =
      render(ctx, "databases", "cluster.conf.j2", [@cluster, "lagrange_backups_enabled=false"])

    assert on =~ ~r/^wal_compression = zstd$/m
    refute off =~ "wal_compression"
  end

  test "deployment/FR-2218/S2 a differential stores changed blocks", ctx do
    conf =
      render(ctx, "backups", "pgbackrest.conf.j2", [
        ~s({"lagrange_db_clusters": [{"name": "platform", "role": "platform", "port": 5432}]}),
        ~s({"lagrange_backup_secret_values": {"BACKUP_ACCESS_KEY_ID": "k", "BACKUP_SECRET_ACCESS_KEY": "s", "PGBACKREST_CIPHER_PASS": "p"}})
      ])

    [global | _stanzas] = String.split(conf, ~r/^\[(?!global)/m)
    assert global =~ ~r/^repo1-bundle=y$/m
    assert global =~ ~r/^repo1-block=y$/m
  end

  defp render(ctx, role, template, vars) do
    dest = Path.join(ctx.tmp_dir, "#{role}-#{template}-#{System.unique_integer([:positive])}")
    defaults = for r <- ~w(platform storage backups), do: "@#{@roles}/#{r}/defaults/main.yml"

    known = [
      "lagrange_product=demo",
      "lagrange_pg_version=18",
      "lagrange_total_mb=4096",
      "lagrange_db_socket=/run/postgresql"
    ]

    {out, status} =
      System.cmd(
        @render,
        [Path.join("#{@roles}/#{role}/templates", template), dest] ++ defaults ++ known ++ vars,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end
end
