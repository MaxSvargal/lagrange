defmodule Lagrange.Hosting.ProbeUnitTest do
  @moduledoc "`deployment/FR-277`: the sandbox probe runs unprivileged; only its record step is root."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @probe Path.expand(
           "../../../priv/ansible/roles/builder_platform/templates/product-probe@.service.j2",
           __DIR__
         )
  @platform Path.join(LagrangeHost.package_roles(), "platform/defaults/main.yml")

  defp unit(dir) do
    dest = Path.join(dir, "demo-probe@.service")

    {out, status} =
      System.cmd(
        @render,
        [
          @probe,
          dest,
          "@#{@platform}",
          "lagrange_product=demo",
          "lagrange_release_name=demo",
          "lagrange_uid=1001"
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    dest |> File.read!() |> String.split("\n", trim: true)
  end

  defp values(lines, key),
    do: for(line <- lines, [^key, value] <- [String.split(line, "=", parts: 2)], do: value)

  test "the probe runs as the serve account in a user namespace", %{tmp_dir: dir} do
    lines = unit(dir)

    assert values(lines, "User") == ["demo"]
    assert [exec_start] = values(lines, "ExecStart")
    assert exec_start =~ ~r"^/usr/bin/unshare --user .* -- /opt/demo/deployed/slot-%i/bin/demo "
  end

  test "only the record step runs with full privileges", %{tmp_dir: dir} do
    privileged =
      for line <- unit(dir),
          [key, value] <- [String.split(line, "=", parts: 2)],
          String.starts_with?(key, "Exec"),
          value =~ ~r/^[-@:]*[+!]/,
          do: line

    assert privileged == ["ExecStopPost=+/usr/local/bin/demo-sandbox-launch record %i"]
    assert values(unit(dir), "PermissionsStartOnly") == []
  end
end
