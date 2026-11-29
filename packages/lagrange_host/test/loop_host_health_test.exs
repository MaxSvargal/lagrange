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

  # `journalctl` logs four restarts of each unit and one error line; `id` answers 1000;
  # `ssh` answers the lane gate's `load`; one `claude` runs in a loop unit.
  @stubs %{
    "journalctl" => ~S"""
    #!/bin/sh
    case "$*" in
      *_SYSTEMD_USER_UNIT=*) echo "** (UndefinedFunctionError) function Resher.X.name/0 is undefined" ;;
      *USER_UNIT=*) for i in 1 2 3 4; do echo "x: Scheduled restart job, restart counter is at $i."; done ;;
    esac
    """,
    "id" => "#!/bin/sh\necho 1000\n",
    "ssh" => "#!/bin/sh\necho \"$*\" >> \"$STUB_LOG\"\necho \"3.5 64\"\n"
  }

  defp collect(dir, accounts) do
    stub = Path.join(dir, "systemctl")
    File.write!(stub, @systemctl)
    File.chmod!(stub, 0o755)

    for {name, body} <- @stubs do
      File.write!(Path.join(dir, name), body)
      File.chmod!(Path.join(dir, name), 0o755)
    end

    proc = Path.join(dir, "proc")

    for {pid, comm, cgroup} <- [
          {"11", "claude", "0::/user.slice/lagrange-loop-0a1b2c3d.service"},
          {"12", "claude", "0::/user.slice/session-1.scope"},
          {"13", "beam.smp", "0::/user.slice/lagrange-loop-0a1b2c3d.service"}
        ] do
      File.mkdir_p!(Path.join(proc, pid))
      File.write!(Path.join([proc, pid, "comm"]), comm <> "\n")
      File.write!(Path.join([proc, pid, "cgroup"]), cgroup <> "\n")
    end

    out = Path.join(dir, "units")

    {_, status} =
      System.cmd(@collector, [out | accounts],
        env: [
          {"LAGRANGE_SYSTEMCTL", stub},
          {"LAGRANGE_JOURNALCTL", Path.join(dir, "journalctl")},
          {"LAGRANGE_ID", Path.join(dir, "id")},
          {"LAGRANGE_SSH", Path.join(dir, "ssh")},
          {"LAGRANGE_PROC", proc},
          {"LAGRANGE_CHECK_HOSTS", "gate@ci:lagrange"},
          {"STUB_LOG", Path.join(dir, "log")}
        ],
        stderr_to_stdout: true
      )

    {status, out}
  end

  @tag scenario: "deployment/FR-1616/S1"
  test "the collector writes each scope's failed units and timers, in UTC", %{tmp_dir: dir} do
    {0, out} = collect(dir, ["dev1"])

    assert File.ls!(out) |> Enum.sort() ==
             ~w(agents-host.txt checkload-gate@ci.txt failed-dev1.txt failed-system.txt restarts-dev1.txt timers-dev1.txt timers-system.txt)

    assert File.read!(Path.join(out, "failed-dev1.txt")) =~ "lagrange-dev1-x.service"
    assert File.read!(Path.join(out, "timers-system.txt")) =~ "Id=lagrange-system.timer"
    assert File.read!(Path.join(out, "timers-system.txt")) =~ "TZ=UTC"

    log = File.read!(Path.join(dir, "log"))
    assert log =~ "--user -M dev1@ list-units --failed --plain --no-legend"
  end

  @tag scenario: "deployment/FR-1686/S1"
  test "the collector writes the restarts of each loop unit, the agents of the loops and the check host load",
       %{tmp_dir: dir} do
    {0, out} = collect(dir, ["dev1"])

    assert File.read!(Path.join(out, "restarts-dev1.txt")) ==
             "lagrange-dev1-x.service 4 ** (UndefinedFunctionError) function Resher.X.name/0 is undefined\n"

    assert File.read!(Path.join(out, "agents-host.txt")) == "agents 1\n"
    assert File.read!(Path.join(out, "checkload-gate@ci.txt")) == "load 3.5 64\n"
    assert File.read!(Path.join(dir, "log")) =~ "gate@ci lagrange-lane-gate lagrange load"
  end

  @tag scenario: "deployment/FR-1686/S1"
  test "the load verb of the lane gate prints the one-minute load and the CPUs and takes no seat",
       %{
         tmp_dir: dir
       } do
    loadavg = Path.join(dir, "loadavg")
    File.write!(loadavg, "2.25 3.00 4.00 1/100 1\n")
    gate = Path.join(@role, "files/lagrange-lane-gate")

    assert {out, 0} =
             System.cmd(gate, ["lagrange", "load"],
               env: [{"LAGRANGE_LANE_GATE_LOADAVG", loadavg}]
             )

    assert out =~ ~r/^2\.25 [1-9]\d*\n$/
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
