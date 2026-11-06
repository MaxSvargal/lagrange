defmodule LagrangeHost.SlotUnitLimitsTest do
  @moduledoc "`deployment/FR-216/S1`: a release slot runs with room for its connections."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()

  defp service_section(dir) do
    dest = Path.join(dir, "shop@.service")
    defaults = "@" <> Path.join(@roles, "platform/defaults/main.yml")
    src = Path.join(@roles, "platform/templates/product@.service.j2")

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [src, dest, defaults, "lagrange_release_name=shop", "lagrange_uid=1001"],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out

    [_, rest] = dest |> File.read!() |> String.split("[Service]\n")
    [section | _] = String.split(rest, "\n[")
    String.split(section, "\n", trim: true)
  end

  describe "deployment/FR-216/S1" do
    @describetag scenario: "deployment/FR-216/S1"

    @tag subject: "deployment/FR-216/S1"
    test "the slot unit's service section sets a descriptor limit of 65536", %{tmp_dir: dir} do
      assert "LimitNOFILE=65536" in service_section(dir)
    end
  end
end
