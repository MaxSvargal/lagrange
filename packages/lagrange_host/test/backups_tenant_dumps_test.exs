defmodule LagrangeHost.BackupsTenantDumpsTest do
  @moduledoc """
  A tenant database is dumped with `pg_dump -Fc` straight into a restic repository on another host
  and never kept on the platform host (`deployment/FR-2226`). Runs the rendered script on stubs.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @repo "sftp:tenantbackup@217.194.148.240:/repo"

  @tenants ~s({"lagrange_db_extra_clusters": [{"name": "tenants", "port": 5433, "role": "tenant", "shared_mb": 128, "cache_mb": 256, "work_mb": 8, "max_conn": 100}]})

  @bins %{
    "runuser" => ~S"""
    #!/bin/sh
    while [ "$1" != "--" ]; do shift; done
    shift
    exec "$@"
    """,
    "psql" => ~S"""
    #!/bin/sh
    echo "psql $*" >>"$STUB_LOG"
    for db in $STUB_DBS; do echo "$db"; done
    """,
    "pg_dump" => ~S"""
    #!/bin/sh
    echo "pg_dump $*" >>"$STUB_LOG"
    for db in "$@"; do last="$db"; done
    echo "PGDMP-$last"
    [ "$last" != "$STUB_FAIL_DB" ] || exit 1
    """,
    "restic" => ~S"""
    #!/bin/sh
    echo "restic $*" >>"$STUB_LOG"
    for a in "$@"; do verb="$a"; case "$a" in backup | forget | init | cat) break ;; esac; done
    case "$verb" in
    backup)
      cat >/dev/null
      echo "snapshot abc$(grep -c 'backup --stdin' "$STUB_LOG") saved"
      ;;
    esac
    exit 0
    """,
    "logger" => "#!/bin/sh\necho \"logger $*\" >>\"$STUB_LOG\"\n"
  }

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "state"))
    %{bin: bin}
  end

  describe "deployment/FR-2226/S1" do
    @describetag scenario: "deployment/FR-2226/S1"

    test "each database streams into the repository and nothing is written to disk", ctx do
      {status, log, out} = run(ctx, "alpha beta", "")

      assert status == 0, out
      assert log =~ ~r/^pg_dump .*-Fc .*-p 5433 .*-d alpha$/m
      assert log =~ ~r/^pg_dump .*-Fc .*-p 5433 .*-d beta$/m
      assert log =~ ~r/^restic .*backup --stdin .*--stdin-filename \/alpha\.dump/m
      assert log =~ ~r/^restic .*backup --stdin .*--stdin-filename \/beta\.dump/m
      refute log =~ ~r/pg_dump .*(-f |--file)/
      refute log =~ ~r/restic .*backup .*(-f |--file)/
      assert [_] = Regex.scan(~r/^restic .*forget --keep-daily 7 --keep-weekly 4 --prune$/m, log)
      assert File.ls!(Path.join(ctx.tmp_dir, "state")) == []
    end
  end

  describe "deployment/FR-2226/S2" do
    @describetag scenario: "deployment/FR-2226/S2"

    test "a failed dump is forgotten, the rest are stored and the unit fails", ctx do
      {status, log, out} = run(ctx, "alpha beta gamma", "beta")

      assert status != 0, out
      assert log =~ "--stdin-filename /alpha.dump"
      assert log =~ "--stdin-filename /gamma.dump"
      assert log =~ ~r/^restic .*forget abc2$/m
      refute log =~ ~r/^restic .*forget abc1$/m
      refute log =~ ~r/^restic .*forget abc3$/m
      assert File.read!(Path.join(ctx.tmp_dir, "state/tenant-dumps.detail")) =~ "beta"
    end
  end

  describe "deployment/FR-2226/S3" do
    @describetag scenario: "deployment/FR-2226/S3"

    test "the unit and its script exist with the repository set and not without", ctx do
      with = names(ctx, "lagrange_backup_own_units | map(attribute='name')", @repo)
      without = names(ctx, "lagrange_backup_own_units | map(attribute='name')", "")
      scripts = names(ctx, "lagrange_backup_own_scripts", @repo)
      no_scripts = names(ctx, "lagrange_backup_own_scripts", "")

      assert with =~ "tenant-dumps"
      assert with =~ "platform-full"
      refute without =~ "tenant-dumps"
      assert scripts =~ "demo-tenant-dumps"
      refute no_scripts =~ "tenant-dumps"
    end
  end

  defp names(ctx, expression, repo) do
    File.write!(Path.join(ctx.tmp_dir, "expr.j2"), "{{ #{expression} | join(' ') }}")
    render(ctx, Path.join(ctx.tmp_dir, "expr.j2"), ["lagrange_tenant_backup_repo=#{repo}"])
  end

  defp run(ctx, dbs, fail) do
    script = render_script(ctx)
    log = Path.join(ctx.tmp_dir, "log")
    File.write!(log, "")

    {out, status} =
      System.cmd(script, [],
        env: [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"STUB_LOG", log},
          {"STUB_DBS", dbs},
          {"STUB_FAIL_DB", fail}
        ],
        stderr_to_stdout: true
      )

    {status, File.read!(log), out}
  end

  defp render_script(ctx) do
    dest =
      render_to(ctx, Path.join("#{@roles}/backups/templates", "product-tenant-dumps.j2"), [
        "lagrange_tenant_backup_repo=#{@repo}",
        "lagrange_backup_state_dir=#{ctx.tmp_dir}/state"
      ])

    File.chmod!(dest, 0o755)
    dest
  end

  defp render(ctx, src, vars), do: ctx |> render_to(src, vars) |> File.read!()

  defp render_to(ctx, src, vars) do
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
    dest
  end
end
