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
    %{restore: restore, bin: bin}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  defp in_place(%{restore: restore, bin: bin, tmp_dir: dir}, states) do
    File.write!(
      Path.join(dir, "states"),
      Enum.map_join(states, &"#{elem(&1, 0)} #{elem(&1, 1)}\n")
    )

    System.cmd(restore, ~w(cluster tenants --in-place),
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
  end
end
