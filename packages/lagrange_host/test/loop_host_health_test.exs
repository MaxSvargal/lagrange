defmodule LagrangeHost.LoopHostHealthTest do
  # protects: deployment/FR-1616 the collector writes the failed units and the
  # lagrange timers of the system and of each loop account, names a scope it
  # cannot read, names the beams that compile or test on the host
  # (coding-loop/FR-1920), and the loop_host role installs it with the health pass's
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
             ~w(builds-host.txt failed-dev1.txt failed-system.txt fallback-host.txt timers-dev1.txt timers-system.txt)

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

  @tag scenario: "deployment/FR-1931/S2"
  test "the collector writes the last log line of each failed system unit it is given a log for",
       %{tmp_dir: dir} do
    stub = Path.join(dir, "systemctl")
    File.write!(stub, @systemctl)
    File.chmod!(stub, 0o755)
    out = Path.join(dir, "units")
    log = Path.join(dir, "system-x.log")
    other = Path.join(dir, "other.log")
    File.write!(log, "first\n** (File.Error) permission denied\n\n")
    File.write!(other, "never read\n")

    {_, 0} =
      System.cmd(@collector, [out],
        env: [
          {"LAGRANGE_SYSTEMCTL", stub},
          {"STUB_LOG", Path.join(dir, "log")},
          {"LAGRANGE_UNIT_LOGS", "lagrange-system-x.service=#{log} lagrange-ok.service=#{other}"}
        ]
      )

    assert File.read!(Path.join(out, "lasterr-system.txt")) ==
             "lagrange-system-x.service\t** (File.Error) permission denied\n"
  end

  @tag scenario: "coding-loop/FR-1920/S1"
  test "the collector names each beam past 2 minutes in a mix project but the loop VM, and the free seats",
       %{
         tmp_dir: dir
       } do
    proc = Path.join(dir, "proc")

    for {pid, cwd, run} <- [
          {"101", "a", "LAGRANGE_MIX_RUN=local-vm:9"},
          {"102", "b", "LAGRANGE_MIX_RUN=local-vm:102"},
          {"103", "c", "LAGRANGE_MIX_RUN=fallback:103"},
          {"104", "a", ""}
        ] do
      File.mkdir_p!(Path.join(proc, pid))
      File.mkdir_p!(Path.join(dir, cwd))
      File.write!(Path.join([dir, cwd, "mix.exs"]), "")
      File.ln_s!(Path.join(dir, cwd), Path.join([proc, pid, "cwd"]))
      File.write!(Path.join([proc, pid, "environ"]), "X=1\0" <> run <> "\0")
    end

    ps = Path.join(dir, "ps")

    File.write!(ps, """
    #!/bin/sh
    printf "  101 300 dev1 beam.smp\\n  102 900 dev1 beam.smp\\n  103 200 dev2 beam.smp\\n  104 60 dev1 beam.smp\\n  105 999 dev1 bash\\n"
    """)

    File.chmod!(ps, 0o755)
    stub = Path.join(dir, "systemctl")
    File.write!(stub, "#!/bin/sh\nexit 0\n")
    File.chmod!(stub, 0o755)
    ssh = Path.join(dir, "ssh")

    File.write!(
      ssh,
      "#!/bin/sh\nfor a; do r=$p; p=$a; done\ncase $r in lagrange) echo \"lane-gate: 3 of 16 seats of $r free\" ;; *) exit 255 ;; esac\n"
    )

    File.chmod!(ssh, 0o755)
    conf = Path.join(dir, "mix.env")
    File.write!(conf, "LAGRANGE_MIX_HOST=gate@seat\nLAGRANGE_MIX_REPOS=\"lagrange resher\"\n")
    out = Path.join(dir, "units")

    {_, 0} =
      System.cmd(@collector, [out],
        env: [
          {"LAGRANGE_SYSTEMCTL", stub},
          {"LAGRANGE_PS", ps},
          {"LAGRANGE_PROC", proc},
          {"LAGRANGE_MIX_CONF", conf},
          {"LAGRANGE_MIX_SSH", ssh}
        ],
        stderr_to_stdout: true
      )

    assert File.read!(Path.join(out, "builds-host.txt")) ==
             "build 101 300 dev1 #{Path.join(dir, "a")}\nfallback 103 200 dev2 #{Path.join(dir, "c")}\n"

    assert File.read!(Path.join(out, "seats-host.txt")) ==
             "free lagrange 3 16\nunreachable resher\n"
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
        "lagrange_health_accounts" => ["dev1", "dev2"],
        "lagrange_agent_share_accounts" => ["dev1", "dev2"]
      },
      ["health.yml"],
      []
    )

    assert File.stat!(script).mode |> Bitwise.band(0o111) != 0
    service = File.read!(Path.join(units, "lagrange-health.service"))
    assert service =~ "ExecStartPre=+#{script} /run/lagrange-health dev1 dev2\n"
    access = Path.join(Path.dirname(script), "lagrange-agent-share-access")
    assert File.stat!(access).mode |> Bitwise.band(0o111) != 0
    assert service =~ "ExecStartPre=+#{access} lagrange-steward /home 180 dev1 dev2\n"
    assert service =~ "health --units /run/lagrange-health --agent-share --disk"
    assert service =~ "exec mix lagrange.loop health --units /run/lagrange-health"
    assert service =~ "--slo'\n"
    assert service =~ "User=lagrange-steward\n"
    assert File.read!(Path.join(units, "lagrange-health.timer")) =~ "OnUnitActiveSec=2min\n"
  end
end
