defmodule LagrangeHost.CutoverSudoersTest do
  @moduledoc "`deployment/FR-319`: the cutover account may run every unit operation release.sh runs."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()

  @hosting Path.expand("../../lagrange_hosting/priv/ansible/roles", __DIR__)

  defp sudoers(dir, extra \\ []) do
    dest = Path.join(dir, "sudoers")

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@roles, "accounts/templates/cutover.sudoers.j2"),
          dest,
          "@#{@roles}/accounts/defaults/main.yml",
          "lagrange_product=demo"
          | extra
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out

    if visudo = System.find_executable("visudo") do
      {check, checked} = System.cmd(visudo, ["-c", "-f", dest], stderr_to_stdout: true)
      assert checked == 0, check
    end

    File.read!(dest)
  end

  @tag scenario: "deployment/FR-319/S1"
  test "the cutover account may start each slot's sandbox probe", %{tmp_dir: dir} do
    granted = sudoers(dir)

    for slot <- ~w(a b) do
      assert granted =~ "/usr/bin/systemctl start demo-probe@#{slot}.service,"
    end
  end

  @tag scenario: "deployment/FR-277/S1"
  test "hosting's declared probe start is granted once per slot", %{tmp_dir: dir} do
    declared = LagrangeHost.Playbook.manifest(@hosting).cutover
    assert "start %{product}-probe@%{slot}.service" in declared

    granted = sudoers(dir, [JSON.encode!(%{"lagrange_cutover_operations" => declared})])

    for slot <- ~w(a b) do
      assert [_] =
               Regex.scan(~r"/usr/bin/systemctl start demo-probe@#{slot}\.service[,\n]", granted)
    end
  end
end
