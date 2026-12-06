defmodule LagrangeHost.SlotEnvDomainsTest do
  @moduledoc "`deployment/FR-521`: each slot's environment carries its tenant row's domains."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @templates Path.join(LagrangeHost.package_roles(), "platform/templates")

  defp slot_env(root, vars) do
    dest = Path.join(root, "slot.env")

    vars =
      Map.merge(
        %{
          "lagrange_slot" => "a",
          "lagrange_slot_ready_ask" => "",
          "lagrange_release_name" => "shop",
          "lagrange_product" => "shop",
          "lagrange_default_slot_table" => %{"a" => %{"port_base" => 4000, "dist_port" => 4370}}
        },
        vars
      )

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [
          Path.join(@templates, "slot.env.j2"),
          dest,
          "@" <> Path.join(@templates, "../defaults/main.yml"),
          JSON.encode!(vars)
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  describe "deployment/FR-521/S1" do
    @describetag scenario: "deployment/FR-521/S1"

    test "a row with three domains writes them comma-joined in row order", %{tmp_dir: root} do
      domains = ["shop.example", "www.shop.example", "alias.shop.example"]

      assert slot_env(root, %{"lagrange_slot_domains" => domains}) =~
               "\nLAGRANGE_DOMAINS=shop.example,www.shop.example,alias.shop.example\n"
    end
  end

  describe "deployment/FR-521/S2" do
    @describetag scenario: "deployment/FR-521/S2"

    test "a row without domains writes no line", %{tmp_dir: root} do
      refute slot_env(root, %{}) =~ "LAGRANGE_DOMAINS"
      refute slot_env(root, %{"lagrange_slot_domains" => []}) =~ "LAGRANGE_DOMAINS"
    end
  end
end
