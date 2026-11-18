defmodule LagrangeHost.CutoverSudoersTest do
  @moduledoc "`deployment/FR-319`: the cutover account may run every unit operation release.sh runs."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()

  defp sudoers(dir) do
    dest = Path.join(dir, "sudoers")

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@roles, "accounts/templates/cutover.sudoers.j2"),
          dest,
          "@#{@roles}/accounts/defaults/main.yml",
          "lagrange_product=demo"
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  @tag scenario: "deployment/FR-319/S1"
  test "the cutover account may start each slot's sandbox probe", %{tmp_dir: dir} do
    granted = sudoers(dir)

    for slot <- ~w(a b) do
      assert granted =~ "/usr/bin/systemctl start demo-probe@#{slot}.service,"
    end
  end
end
