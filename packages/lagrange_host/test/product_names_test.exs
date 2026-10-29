defmodule LagrangeHost.ProductNamesTest do
  @moduledoc "`deployment/FR-093`: the roles derive every per-product name from `lagrange_product`."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @slot Path.join(@roles, "platform/templates/slot.env.j2")
  @table ~s({"axonn_slot_table": {"a": {"port_base": 4000, "dist_port": 4370}, "b": {"port_base": 4100, "dist_port": 4470}}})
  @facts ["axonn_uid=1001", "axonn_agent_cli_prefix=/opt/agents"]

  @probe """
  role={{ axonn_platform_db_user }}
  database={{ axonn_platform_db_name }}
  {% for line in axonn_platform_hardening[:5] %}{{ line }}
  {% endfor %}release={{ axonn_release_root }}
  storage={{ axonn_storage_dir }}
  deployed={{ axonn_deployed_dir }}
  unit={{ axonn_backup_platform_unit }}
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
    out = render(dir, "slot-a.env", @slot, [@table, "axonn_slot=a" | vars])
    Regex.scan(~r/\w+@127\.0\.0\.1/, out) |> List.flatten()
  end

  describe "deployment/FR-093/S1" do
    @describetag scenario: "deployment/FR-093/S1"

    @tag subject: "deployment/FR-093/S1"
    test "axonn's inventory renders today's names", %{tmp_dir: dir} do
      vars = ["axonn_release_name=axonn"]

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
             unit=axonn.service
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
      vars = ["axonn_release_name=axonn", "lagrange_product=reelsberry"]
      out = names(dir, vars)

      assert out =~ "role=reelsberry_app\n"
      assert out =~ "EnvironmentFile=/etc/reelsberry/reelsberry.env\n"
      refute out =~ "axonn"
      assert nodes(dir, vars) == ["reelsberry_a@127.0.0.1", "reelsberry_b@127.0.0.1"]
    end
  end
end
