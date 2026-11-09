defmodule LagrangeHost.ProductNamesTest do
  @moduledoc "`deployment/FR-093`: the roles derive every per-product name from `lagrange_product`."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @slot Path.join(@roles, "platform/templates/slot.env.j2")
  @slot_flags Path.join(@roles, "platform/templates/slot.vm.args.j2")
  @table ~s({"lagrange_default_slot_table": {"a": {"port_base": 4000, "dist_port": 4370}, "b": {"port_base": 4100, "dist_port": 4470}}})
  @facts ["lagrange_uid=1001", "lagrange_agent_cli_prefix=/opt/agents"]

  @probe """
  role={{ lagrange_platform_db_user }}
  database={{ lagrange_platform_db_name }}
  {% for line in lagrange_platform_hardening[:5] %}{{ line }}
  {% endfor %}release={{ lagrange_release_root }}
  storage={{ lagrange_storage_dir }}
  deployed={{ lagrange_deployed_dir }}
  units={{ lagrange_backup_platform_units | join(',') }}
  """

  defp render(dir, name, src, vars) do
    dest = Path.join(dir, name)

    defaults =
      for role <- ~w(platform storage backups),
          do: "@" <> Path.join(@roles, "#{role}/defaults/main.yml")

    {out, status} =
      System.cmd(@render, [src, dest | defaults ++ @facts ++ vars],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  defp names(dir, vars) do
    probe = Path.join(dir, "probe.j2")
    File.write!(probe, @probe)
    render(dir, "probe", probe, vars)
  end

  defp nodes(dir, vars) do
    vars = [@table, "lagrange_slot=a" | vars]

    out =
      render(dir, "slot-a.env", @slot, vars) <> render(dir, "slot-a.vm.args", @slot_flags, vars)

    Regex.scan(~r/\w+@127\.0\.0\.1/, out) |> List.flatten()
  end

  describe "deployment/FR-093/S1" do
    @describetag scenario: "deployment/FR-093/S1"

    @tag subject: "deployment/FR-093/S1"
    test "axonn's inventory renders today's names", %{tmp_dir: dir} do
      vars = ["lagrange_release_name=axonn"]

      assert names(dir, vars) == """
             role=axonn_app
             database=axonn_prod
             User=axonn
             Group=axonn
             Slice=axonn.slice
             WorkingDirectory=/opt/axonn
             EnvironmentFile=/etc/axonn/axonn.env
             release=/opt/axonn/current
             storage=/var/lib/axonn
             deployed=/opt/axonn/deployed
             units=axonn.service,axonn@a.service,axonn@b.service
             """

      assert nodes(dir, vars) == ["axonn_a@127.0.0.1", "axonn_b@127.0.0.1"]
    end
  end

  describe "deployment/FR-093/S2" do
    @describetag scenario: "deployment/FR-093/S2"

    @tag subject: "deployment/FR-093/S2"
    test "lagrange_product: reelsberry names reelsberry's role, env file and nodes", %{
      tmp_dir: dir
    } do
      vars = ["lagrange_release_name=axonn", "lagrange_product=reelsberry"]
      out = names(dir, vars)

      assert out =~ "role=reelsberry_app\n"
      assert out =~ "EnvironmentFile=/etc/reelsberry/reelsberry.env\n"
      refute out =~ "axonn"
      assert nodes(dir, vars) == ["reelsberry_a@127.0.0.1", "reelsberry_b@127.0.0.1"]
    end
  end

  describe "deployment/FR-099/S2" do
    @describetag scenario: "deployment/FR-099/S2"

    @tag subject: "deployment/FR-099/S2"
    test "a second product's units, paths and accounts name no other product", %{tmp_dir: dir} do
      vars = [
        "lagrange_release_name=reelsberry",
        "lagrange_product=reelsberry",
        "lagrange_mise_data=/opt/mise",
        "lagrange_mise_config=/etc/mise.toml",
        "lagrange_erlang_version=28.0",
        "lagrange_epmd_port=4369",
        @table
      ]

      rendered =
        for src <-
              ~w(platform/templates/product.service.j2 platform/templates/product@.service.j2
                      platform/templates/product-setup@.service.j2 platform/templates/product-ready.service.j2
                      platform/templates/product-epmd.service.j2 backups/templates/product-files-snapshot.j2) do
          render(dir, Path.basename(src, ".j2"), Path.join(@roles, src), vars)
        end

      assert Enum.join(rendered) =~ "reelsberry"
      refute Enum.join([names(dir, vars) | rendered]) =~ ~r/axonn/i
    end
  end
end
