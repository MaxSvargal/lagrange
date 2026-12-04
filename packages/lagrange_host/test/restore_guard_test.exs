defmodule LagrangeHost.RestoreGuardTest do
  @moduledoc "`deployment/FR-147`: an in-place restore refuses while any product's unit serves."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @template Path.join(@roles, "backups/templates/product-restore.j2")

  setup %{tmp_dir: dir} do
    restore = Path.join(dir, "demo-restore")

    defaults =
      for role <- ~w(platform storage backups), do: "@#{@roles}/#{role}/defaults/main.yml"

    vars = [
      "lagrange_product=demo",
      "lagrange_pg_version=18",
      "lagrange_host_ledger=#{dir}/host.json",
      "lagrange_backup_restic_env=#{dir}/restic.env",
      ~s({"lagrange_products": [{"name": "demo"}, {"name": "shop"}]}),
      ~s({"lagrange_db_clusters": [{"name": "tenants", "role": "tenants", "port": 5433}]})
    ]

    {out, 0} =
      System.cmd(@render, [@template, restore] ++ defaults ++ vars,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert out =~ "CHANGED" or out =~ "SUCCESS", out
    File.chmod!(restore, 0o755)

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    stub(bin, "systemctl", """
    #!/bin/sh
    for unit; do :; done
    state="$(sed -n "s/^$unit //p" #{dir}/states)"
    if [ "$1 $2" = "is-active --quiet" ]; then
      [ "$state" = active ]
      exit
    fi
    echo "${state:-inactive}"
    [ "$state" = active ]
    """)

    stub(bin, "runuser", "#!/bin/sh\necho \"restoring $*\" >>#{dir}/restored\n")
    stub(bin, "restic", "#!/bin/sh\necho \"restic $*\" >>#{dir}/restored\n")
    File.write!(Path.join(dir, "restic.env"), "")
    %{restore: restore, bin: bin}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  defp in_place(
         %{restore: restore, bin: bin, tmp_dir: dir},
         states,
         args \\ ~w(cluster tenants --in-place)
       ) do
    File.write!(
      Path.join(dir, "states"),
      Enum.map_join(states, &"#{elem(&1, 0)} #{elem(&1, 1)}\n")
    )

    System.cmd(restore, args,
      env: [{"PATH", "#{bin}:#{System.get_env("PATH")}"}],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-147" do
    @tag subject: "deployment/FR-147/S1"
    test "S1: a serving or draining unit of any product refuses naming it", ctx do
      for {unit, state} <- [
            {"demo@a.service", "active"},
            {"shop@b.service", "active"},
            {"demo.service", "active"},
            {"demo@b.service", "deactivating"}
          ] do
        {out, status} = in_place(ctx, [{unit, state}])

        assert status == 1, out
        assert out =~ "#{unit} is running"
        refute File.exists?(Path.join(ctx.tmp_dir, "restored"))
      end
    end

    @tag subject: "deployment/FR-147/S2"
    test "S2: with every unit stopped or failed the restore runs", ctx do
      {out, status} =
        in_place(ctx, [{"demo@a.service", "failed"}, {"shop@a.service", "inactive"}])

      assert status == 0, out
      assert File.read!(Path.join(ctx.tmp_dir, "restored")) =~ "--stanza=tenants"
    end

    @tag subject: ["deployment/FR-147/S1", "deployment/FR-207/S6"]
    test "a tenant the ledger holds refuses the cluster restore naming its slot", ctx do
      File.write!(
        Path.join(ctx.tmp_dir, "host.json"),
        ~s({"host": "box", "contract": 2, "tenants": {"blog": {"index": 2}}})
      )

      {out, status} = in_place(ctx, [{"blog@a.service", "active"}])
      assert status == 1, out
      assert out =~ "blog@a.service is running"
      refute File.exists?(Path.join(ctx.tmp_dir, "restored"))
    end

    @tag subject: "deployment/FR-147/S3"
    test "S3: the files restore waits only for units of its own product", ctx do
      files = ~w(files --in-place)

      {out, status} = in_place(ctx, [{"shop@a.service", "active"}], files)
      assert status == 0, out
      assert File.read!(Path.join(ctx.tmp_dir, "restored")) =~ "restic"

      File.rm!(Path.join(ctx.tmp_dir, "restored"))
      {out, status} = in_place(ctx, [{"demo@a.service", "active"}], files)
      assert status == 1, out
      assert out =~ "demo@a.service is running"
      refute File.exists?(Path.join(ctx.tmp_dir, "restored"))
    end
  end
end
