defmodule LagrangeHost.LoopHostHealthTest do
  # protects: deployment/FR-1616 the collector writes the failed units and the
  # lagrange timers of the system and of each loop account, names a scope it
  # cannot read, and the loop_host role installs it with the health pass's
  # service and its two-minute timer.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @collector Path.join(@role, "files/lagrange-health-units")

  # `systemctl` answers by its arguments: the system and dev1 each have one failed
  # unit and one timer; dev2's user manager does not answer.
  @systemctl ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_LOG"
  case "$*" in
    *dev2@*) echo "Failed to connect to bus: No medium found" >&2; exit 1 ;;
  esac
  scope=system
  case "$*" in *dev1@*) scope=dev1 ;; esac
  case "$*" in
    *list-units*) echo "lagrange-$scope-x.service loaded failed failed X of $scope" ;;
    *list-timers*) echo "Sat 2026-11-28 10:00:00 UTC 1min Sat 2026-11-28 09:58:00 UTC 1min ago lagrange-$scope.timer lagrange-$scope.service" ;;
    *show*) for a; do last=$a; done; printf "Id=%s\nLastTriggerUSec=TZ=%s\n" "$last" "$TZ" ;;
  esac
  """

  defp collect(dir, accounts) do
    stub = Path.join(dir, "systemctl")
    File.write!(stub, @systemctl)
    File.chmod!(stub, 0o755)
    out = Path.join(dir, "units")

    {_, status} =
      System.cmd(@collector, [out | accounts],
        env: [{"LAGRANGE_SYSTEMCTL", stub}, {"STUB_LOG", Path.join(dir, "log")}],
        stderr_to_stdout: true
      )

    {status, out}
  end

  @tag scenario: "deployment/FR-1616/S1"
  test "the collector writes each scope's failed units and timers, in UTC", %{tmp_dir: dir} do
    {0, out} = collect(dir, ["dev1"])

    assert File.ls!(out) |> Enum.sort() ==
             ~w(failed-dev1.txt failed-system.txt timers-dev1.txt timers-system.txt)

    assert File.read!(Path.join(out, "failed-dev1.txt")) =~ "lagrange-dev1-x.service"
    assert File.read!(Path.join(out, "timers-system.txt")) =~ "Id=lagrange-system.timer"
    assert File.read!(Path.join(out, "timers-system.txt")) =~ "TZ=UTC"

    log = File.read!(Path.join(dir, "log"))
    assert log =~ "--user -M dev1@ list-units --failed --plain --no-legend"
  end

  @tag scenario: "deployment/FR-1616/S1"
  test "a scope whose systemctl fails is named, and the others are still written", %{
    tmp_dir: dir
  } do
    {0, out} = collect(dir, ["dev2", "dev1"])

    assert File.read!(Path.join(out, "unread-dev2.txt")) =~ "No medium found"
    assert File.exists?(Path.join(out, "failed-dev1.txt"))
    refute File.exists?(Path.join(out, "failed-dev2.txt"))
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-1616/S2"
  test "the role installs the collector, the service and the two-minute timer", %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    script = Path.join(dir, "bin/lagrange-health-units")
    File.mkdir_p!(Path.dirname(script))

    play(
      dir,
      %{
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_unit_dir" => units,
        "lagrange_steward_etc" => Path.join(dir, "etc"),
        "lagrange_steward_checkout" => Path.join(dir, "steward/lagrange"),
        "lagrange_health_units_script" => script,
        "lagrange_health_accounts" => ["dev1", "dev2"]
      },
      ["health.yml"],
      []
    )

    assert File.stat!(script).mode |> Bitwise.band(0o111) != 0
    service = File.read!(Path.join(units, "lagrange-health.service"))
    assert service =~ "ExecStartPre=+#{script} /run/lagrange-health dev1 dev2\n"
    assert service =~ "exec mix lagrange.loop health --units /run/lagrange-health"
    assert service =~ "--slo'\n"
    assert service =~ "User=lagrange-steward\n"
    assert File.read!(Path.join(units, "lagrange-health.timer")) =~ "OnUnitActiveSec=2min\n"
  end
end
