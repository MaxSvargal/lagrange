defmodule LagrangeHost.CutoverUnitOperationsTest do
  @moduledoc "The cutover account's sudoers holds the unit operations and nothing wider (`deployment/FR-1515`)."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()

  @units for(
           slot <- ~w(a b),
           op <- [
             "start demo-probe@#{slot}.service",
             "start demo-setup@#{slot}.service",
             "start demo@#{slot}.service",
             "stop demo@#{slot}.service",
             "stop --no-block demo@#{slot}.service",
             "enable demo@#{slot}.service",
             "disable demo@#{slot}.service"
           ],
           do: op
         ) ++
           [
             "start demo-backup-before-setup.service",
             "stop --no-block demo.service",
             "disable demo.service",
             "enable demo.service",
             "restart demo-setup.service",
             "restart demo.service",
             "restart demo-ready.service",
             "reload caddy.service"
           ]

  setup %{tmp_dir: dir} do
    dest = Path.join(dir, "sudoers")

    {out, 0} =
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

    assert out =~ "CHANGED", out

    entries =
      for line <- dest |> File.read!() |> String.split("\n"),
          line = String.trim(line),
          line != "" and not String.starts_with?(line, "#") do
        [user, rest] = String.split(line, ~r/\s+/, parts: 2)
        [_, commands] = Regex.run(~r/NOPASSWD:\s*(.*)$/, rest)
        {user, rest, commands |> String.split(",") |> Enum.map(&String.trim/1)}
      end

    %{entries: entries}
  end

  @tag scenario: "deployment/FR-1515/S1"
  test "the root unit operations are exactly the release script's, with no wildcard", %{
    entries: entries
  } do
    assert Enum.all?(entries, fn {user, _, _} -> user == "demo-deploy" end)
    {as_root, _} = Enum.split_with(entries, fn {_, rest, _} -> rest =~ ~r/^ALL=\(root\)\s/ end)
    assert [{_, _, commands}, {_, _, [_scope]}] = as_root

    assert Enum.sort(commands) == Enum.sort(for op <- @units, do: "/usr/bin/systemctl #{op}")
    refute Enum.any?(commands, &(&1 =~ ~r/\*|\bALL\b/))
  end

  @tag scenario: "deployment/FR-1515/S2"
  test "one root scope is pinned to the build account's slice, user and group", %{
    entries: entries
  } do
    scopes = for {_, _, [command]} <- entries, command =~ "systemd-run", do: command

    assert scopes == [
             "/usr/bin/systemd-run --scope --quiet --collect --slice\\=demo-build.slice " <>
               "--uid\\=demo-ci --gid\\=demo-ci -- *"
           ]
  end

  @tag scenario: "deployment/FR-1515/S3"
  test "one entry runs as the build account", %{entries: entries} do
    as_build = for {_, rest, _} <- entries, rest =~ ~r/^ALL=\((?!root\))/, do: rest
    assert [entry] = as_build
    assert entry =~ ~r/^ALL=\(demo-ci\)\s/
  end
end
