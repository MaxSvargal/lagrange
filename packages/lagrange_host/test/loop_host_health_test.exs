defmodule LagrangeHost.LoopHostHealthTest do
  # protects: deployment/FR-1616 the collector writes the failed units and the
  # lagrange timers of the system and of each loop account, names a scope it
  # cannot read, names the beams that compile or test on the host
  # (coding-loop/FR-1920), and the loop_host role installs it with the health pass's
  # service and its two-minute timer; deployment/FR-2637 the pass reads only what answers at once, raises a late
  # probe stamp or a pass that ended other than success, and holds each step and itself to a wall.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @collector Path.join(@role, "files/lagrange-health-units")

  # `systemctl` answers by its arguments and the runtime dir `setpriv` gives it: the
  # system and dev1 each have one failed unit and one timer; dev2's user manager
  # does not answer.
  @systemctl ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_LOG"
  case "$XDG_RUNTIME_DIR" in
    /run/user/1002) echo "Failed to connect to bus: No medium found" >&2; exit 1 ;;
  esac
  scope=system
  case "$XDG_RUNTIME_DIR" in /run/user/1001) scope=dev1 ;; esac
  case "$*" in
    *list-units*) echo "lagrange-$scope-x.service loaded failed failed X of $scope" ;;
    *list-timers*) echo "Sat 2026-11-28 10:00:00 UTC 1min Sat 2026-11-28 09:58:00 UTC 1min ago lagrange-$scope.timer lagrange-$scope.service" ;;
    *show*) for a; do last=$a; done; printf "Id=%s\nLastTriggerUSec=TZ=%s\n" "$last" "$TZ"
      case "$*" in *,SubState,*) echo SubState=running ;; esac ;;
  esac
  """

  # `journalctl` logs four restarts of each unit and one error line; `id` answers 1002 for dev2 and 1001 else;
  # `ssh` answers the lane gate's `load`; one `claude` runs in a loop unit.
  @stubs %{
    "journalctl" => ~S"""
    #!/bin/sh
    case "$*" in
      *_SYSTEMD_USER_UNIT=*) echo "** (UndefinedFunctionError) function Resher.X.name/0 is undefined" ;;
      *USER_UNIT=*) for i in 1 2 3 4; do echo "x: Scheduled restart job, restart counter is at $i."; done ;;
    esac
    """,
    "id" => "#!/bin/sh\ncase \"$*\" in *dev2) echo 1002 ;; *) echo 1001 ;; esac\n",
    "setpriv" => "#!/bin/sh\necho \"setpriv $*\" >> \"$STUB_LOG\"\nshift 3\nexec \"$@\"\n",
    "ssh" => "#!/bin/sh\necho \"$*\" >> \"$STUB_LOG\"\necho \"3.5 64\"\n"
  }

  defp collect(dir, accounts, overrides \\ %{}) do
    stub = Path.join(dir, "systemctl")
    File.write!(stub, @systemctl)
    File.chmod!(stub, 0o755)

    for {name, body} <- Map.merge(@stubs, overrides) do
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

    conf = Path.join(dir, "mix.env")
    File.write!(conf, "LAGRANGE_MIX_HOST=gate@ci\nLAGRANGE_MIX_REPOS=lagrange\n")
    out = Path.join(dir, "units")

    statuses =
      for mode <- [["--probe"], []] do
        {_, status} =
          System.cmd(@collector, mode ++ [out | accounts],
            env: [
              {"LAGRANGE_SYSTEMCTL", stub},
              {"LAGRANGE_JOURNALCTL", Path.join(dir, "journalctl")},
              {"LAGRANGE_ID", Path.join(dir, "id")},
              {"LAGRANGE_SETPRIV", Path.join(dir, "setpriv")},
              {"LAGRANGE_MIX_SSH", Path.join(dir, "ssh")},
              {"LAGRANGE_MIX_CONF", conf},
              {"LAGRANGE_PROC", proc},
              {"STUB_LOG", Path.join(dir, "log")}
            ],
            stderr_to_stdout: true
          )

        status
      end

    {Enum.max(statuses), out}
  end

  @refusing_ssh "#!/bin/sh\necho 'gate@130.0.0.1: Permission denied (publickey).' >&2\nexit 255\n"

  defp checkhost_line(out),
    do: out |> Path.join("checkhost-gate@ci.txt") |> File.read!() |> String.split(" ")

  @tag scenario: "coding-loop/FR-2169/S1"
  test "the collector counts a check host's consecutive publickey refusals and carries the first failure's time",
       %{tmp_dir: dir} do
    refusing = %{"ssh" => @refusing_ssh}

    {0, out} = collect(dir, [], refusing)
    [t1, "255", "publickey", first, "1", "3\n"] = checkhost_line(out)
    assert first == t1

    {0, ^out} = collect(dir, [], refusing)
    [_, "255", "publickey", ^first, "2", "3\n"] = checkhost_line(out)

    {0, ^out} = collect(dir, [], refusing)
    [_, "255", "publickey", ^first, "3", "3\n"] = checkhost_line(out)

    refute File.exists?(Path.join(out, "unread-gate@ci.txt")),
           "a refusing check host is not a units fault"
  end

  @tag scenario: "coding-loop/FR-2169/S1"
  test "the collector tells host-key, timeout, unreachable and other failures apart", %{
    tmp_dir: dir
  } do
    for {body, class} <- [
          {"echo 'REMOTE HOST IDENTIFICATION HAS CHANGED!' >&2; exit 255", "host-key"},
          {"echo 'ssh: connect to host x port 22: Connection timed out' >&2; exit 255",
           "timeout"},
          {"echo 'ssh: connect to host x port 22: Connection refused' >&2; exit 255",
           "unreachable"},
          {"echo 'boom' >&2; exit 1", "other"}
        ] do
      File.rm_rf!(Path.join(dir, "units"))
      {0, out} = collect(dir, [], %{"ssh" => "#!/bin/sh\n" <> body <> "\n"})
      assert [_, _, ^class, _, "1", _] = checkhost_line(out)
    end
  end

  @tag scenario: "coding-loop/FR-2169/S2"
  test "a successful probe resets the count and names the class ok", %{tmp_dir: dir} do
    {0, out} = collect(dir, [], %{"ssh" => @refusing_ssh})
    {0, ^out} = collect(dir, [], %{"ssh" => @refusing_ssh})
    assert [_, _, "publickey", _, "2", _] = checkhost_line(out)

    {0, ^out} = collect(dir, [])
    assert [_, "0", "ok", "-", "0", "3\n"] = checkhost_line(out)

    {0, ^out} = collect(dir, [], %{"ssh" => @refusing_ssh})
    assert [_, _, "publickey", _, "1", _] = checkhost_line(out)
  end

  @tag scenario: "deployment/FR-1616/S1"
  @tag :linux_host
  test "the collector writes each scope's failed units and timers, in UTC", %{tmp_dir: dir} do
    {0, out} = collect(dir, ["dev1"])

    assert File.ls!(out) |> Enum.sort() ==
             ~w(.stamp-disk .stamp-probe agents-host.txt bare-dev1.txt builds-host.txt checkhost-gate@ci.txt checkload-gate@ci.txt checkout-dev1.txt failed-dev1.txt failed-system.txt fallback-host.txt forward-host.txt heartbeat.txt killed-host.txt lanes-dev1.txt lasterr-system.txt lastwarn-system.txt restarts-dev1.txt restarts-system.txt seats-host.txt slow-host.txt timers-dev1.txt timers-system.txt units-dev1.txt)

    assert File.read!(Path.join(out, "failed-dev1.txt")) =~ "lagrange-dev1-x.service"
    assert File.read!(Path.join(out, "timers-system.txt")) =~ "Id=lagrange-system.timer"
    assert File.read!(Path.join(out, "timers-system.txt")) =~ "TZ=UTC"
    assert File.read!(Path.join(out, "timers-system.txt")) =~ "SubState=running"

    log = File.read!(Path.join(dir, "log"))

    assert log =~
             "setpriv --reuid=1001 --regid=1001 --init-groups env XDG_RUNTIME_DIR=/run/user/1001 "

    assert log =~ ~r{^--user list-units --failed --plain --no-legend$}m
    refute log =~ " -M "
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

  @tag scenario: "coding-loop/FR-1957/S1"
  test "the collector writes each active loop unit with its restart count", %{tmp_dir: dir} do
    systemctl = ~S"""
    #!/bin/sh
    case "$*" in
      *--state=active*) echo "lagrange-loop-resher.service loaded active running L" ;;
      *"show -p NRestarts --value"*) echo 12 ;;
    esac
    """

    {0, out} = collect(dir, ["dev1"], %{"systemctl" => systemctl})

    assert File.read!(Path.join(out, "units-dev1.txt")) =~ ~r/^lagrange-loop-resher.service 12 0 /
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
               env: [{"LAGRANGE_LANE_GATE_LOADAVG", loadavg}, {"LAGRANGE_LANE_GATE_HOMES", dir}]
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

  test "each failed lagrange unit of the system reaches the pass with the warnings of its last run",
       %{tmp_dir: dir} do
    systemctl = """
    #!/bin/sh
    case "$*" in
      *list-units*--failed*)
        echo "lagrange-keeper.service loaded failed failed Keeper"
        echo "lagrange-plain.service loaded failed failed Plain"
        echo "lagrange-logged.service loaded failed failed Logged"
        echo "postgres.service loaded failed failed Not ours" ;;
      *InvocationID*keeper*) echo aa ;;
      *InvocationID*) echo bb ;;
    esac
    """

    journalctl = """
    #!/bin/sh
    case "$*" in
      *warning*=aa) printf 'keeper: apt cache failed\\nkeeper: free 9%% of /, under the floor\\n' ;;
      *warning*) ;;
      *=bb) echo "out of cheese" ;;
    esac
    """

    log = Path.join(dir, "logged.log")
    File.write!(log, "from its own log\n")
    out = Path.join(dir, "units")

    for {name, body} <- [{"systemctl", systemctl}, {"journalctl", journalctl}] do
      File.write!(Path.join(dir, name), body)
      File.chmod!(Path.join(dir, name), 0o755)
    end

    for mode <- [["--probe"], []] do
      {_, 0} =
        System.cmd(@collector, mode ++ [out],
          env: [
            {"LAGRANGE_SYSTEMCTL", Path.join(dir, "systemctl")},
            {"LAGRANGE_JOURNALCTL", Path.join(dir, "journalctl")},
            {"LAGRANGE_MIX_CONF", Path.join(dir, "none.env")},
            {"LAGRANGE_UNIT_LOGS", "lagrange-logged.service=#{log}"}
          ],
          stderr_to_stdout: true
        )
    end

    assert File.read!(Path.join(out, "lasterr-system.txt")) == """
           lagrange-logged.service\tfrom its own log
           lagrange-keeper.service\tkeeper: apt cache failed; keeper: free 9% of /, under the floor
           lagrange-plain.service\tout of cheese
           """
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

    for mode <- [["--probe"], []] do
      {_, 0} =
        System.cmd(@collector, mode ++ [out],
          env: [
            {"LAGRANGE_SYSTEMCTL", stub},
            {"LAGRANGE_PS", ps},
            {"LAGRANGE_PROC", proc},
            {"LAGRANGE_MIX_CONF", conf},
            {"LAGRANGE_MIX_SSH", ssh}
          ],
          stderr_to_stdout: true
        )
    end

    assert File.read!(Path.join(out, "builds-host.txt")) ==
             "build 101 300 dev1 #{Path.join(dir, "a")}\nfallback 103 200 dev2 #{Path.join(dir, "c")}\n"

    assert File.read!(Path.join(out, "seats-host.txt")) ==
             "free lagrange 3 16\nunreachable resher\n"
  end

  @tag scenario: "deployment/FR-9365/S5"
  test "the pass is paced from its end, at idle I/O, on the committed tree" do
    timer = File.read!(Path.join(@role, "templates/lagrange-health.timer.j2"))
    assert timer =~ "OnUnitInactiveSec={{ lagrange_health_every }}\n"
    refute timer =~ "OnUnitActiveSec"
    service = File.read!(Path.join(@role, "templates/lagrange-health.service.j2"))
    assert service =~ "IOSchedulingClass=idle\n"
    assert service =~ "Environment=\"LAGRANGE_MIX_COMMITTED=1\"\n"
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
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_health_trainq_script" => Path.join(dir, "bin/lagrange-health-trainq"),
        "lagrange_health_accounts" => ["dev1", "dev2"],
        "lagrange_agent_share_accounts" => ["dev1", "dev2"],
        "lagrange_loop_check_hosts" => [%{"host" => "check1"}, %{"host" => "check2"}]
      },
      ["health.yml"],
      []
    )

    assert File.stat!(script).mode |> Bitwise.band(0o111) != 0
    service = File.read!(Path.join(units, "lagrange-health.service"))

    assert service =~
             " --gate-stamp /usr/local/bin/lagrange-gate.stamp --check-hosts check1,check2 --check-key /etc/lagrange/check-host.key "

    assert service =~
             "ExecStartPre=+/usr/bin/timeout 20 #{script} /run/lagrange-health dev1 dev2\n"

    access = Path.join(Path.dirname(script), "lagrange-agent-share-access")
    assert File.stat!(access).mode |> Bitwise.band(0o111) != 0
    refute service =~ access
    probe = File.read!(Path.join(units, "lagrange-health-probe.service"))
    assert probe =~ "ExecStartPre=+#{access} lagrange-steward /home 180 dev1 dev2\n"
    assert service =~ "health --units /run/lagrange-health --agent-share --disk"
    assert service =~ "mix lagrange.loop health --units /run/lagrange-health"
    assert service =~ "--slo\n"
    assert service =~ "User=lagrange-steward\n"
    assert File.read!(Path.join(units, "lagrange-health.timer")) =~ "OnUnitInactiveSec=2min\n"
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "coding-loop/FR-1648/S5"
  test "the health unit reads the mirror of every loop repository", %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    root = Path.join(dir, "srv/git")

    play(
      dir,
      %{
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_unit_dir" => units,
        "lagrange_steward_etc" => Path.join(dir, "etc"),
        "lagrange_steward_checkout" => Path.join(dir, "steward/lagrange"),
        "lagrange_health_units_script" => Path.join(dir, "bin/lagrange-health-units"),
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_health_trainq_script" => Path.join(dir, "bin/lagrange-health-trainq"),
        "lagrange_loop_mirror_root" => root,
        "lagrange_loop_repos" => [%{"name" => "demo"}, %{"name" => "other"}]
      },
      ["health.yml"],
      []
    )

    service = File.read!(Path.join(units, "lagrange-health.service"))
    assert service =~ " --mirrors #{root}/demo.git:#{root}/other.git --slo"
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-2637/S4"
  test "the role walls the pass and runs the walks and the network probes beside it", %{
    tmp_dir: dir
  } do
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
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_health_trainq_script" => Path.join(dir, "bin/lagrange-health-trainq"),
        "lagrange_health_accounts" => ["dev1", "dev2"],
        "lagrange_agent_share_accounts" => ["dev1", "dev2"]
      },
      ["health.yml"],
      []
    )

    read = &File.read!(Path.join(units, &1))
    pass = read.("lagrange-health.service")
    assert pass =~ "TimeoutStartSec=5min\n"
    assert pass =~ "Environment=\"LAGRANGE_HEALTH_STEP_SECONDS=5\"\n"

    assert pass =~
             "ExecStopPost=/bin/sh -c 'echo \"$$SERVICE_RESULT\" > /run/lagrange-health/.pass-result'\n"

    refute pass =~ "--probe"

    probe = read.("lagrange-health-probe.service")
    assert probe =~ "ExecStart=+#{script} --probe /run/lagrange-health dev1 dev2\n"
    assert probe =~ "fetch --quiet origin +refs/heads/green:refs/remotes/origin/green\n"
    assert probe =~ "IOSchedulingClass=idle\n"

    disk = read.("lagrange-health-disk.service")
    assert disk =~ "ExecStart=#{script} --disk /run/lagrange-health dev1 dev2\n"
    assert disk =~ "Environment=\"LAGRANGE_SEAT_ROOT=lane-gate\"\n"
    assert disk =~ "Nice=19\nIOSchedulingClass=idle\n"

    assert read.("lagrange-health-probe.timer") =~ "OnUnitInactiveSec=1min\n"
    assert read.("lagrange-health-disk.timer") =~ "OnUnitInactiveSec=10min\n"
  end

  defp pass(dir, out, env) do
    stub = Path.join(dir, "systemctl")
    File.write!(stub, @systemctl)
    File.chmod!(stub, 0o755)

    System.cmd(@collector, [out],
      env:
        [
          {"LAGRANGE_SYSTEMCTL", stub},
          {"LAGRANGE_MIX_CONF", Path.join(dir, "absent.env")},
          {"LAGRANGE_PROC", Path.join(dir, "proc")},
          {"STUB_LOG", Path.join(dir, "log")}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  @tag scenario: "deployment/FR-2637/S2"
  test "a probe stamp past its bound and a pass that timed out are each a slow line", %{
    tmp_dir: dir
  } do
    out = Path.join(dir, "units")
    {_, 0} = pass(dir, out, [])
    assert File.read!(Path.join(out, "slow-host.txt")) == "", "a missing stamp counts from now"

    now = System.os_time(:second)
    File.write!(Path.join(out, ".stamp-probe"), "#{now - 900}\n")
    File.write!(Path.join(out, ".stamp-disk"), "#{now - 60}\n")
    File.write!(Path.join(out, ".pass-result"), "timeout\n")
    {_, 0} = pass(dir, out, [])

    assert [probe, "pass ended timeout"] =
             out |> Path.join("slow-host.txt") |> File.read!() |> String.split("\n", trim: true)

    assert probe =~ ~r/^probe last finished 9\d\d s ago, over its bound of 600 s$/
    File.write!(Path.join(out, ".pass-result"), "success\n")
    {_, 0} = pass(dir, out, [{"LAGRANGE_HEALTH_PROBE_BOUND", "3600"}])
    assert File.read!(Path.join(out, "slow-host.txt")) == ""
  end

  @tag scenario: "deployment/FR-2637/S3"
  test "a step past its wall is its scope's unread file and the pass still ends", %{
    tmp_dir: dir
  } do
    out = Path.join(dir, "units")
    ps = Path.join(dir, "ps")
    File.write!(ps, "#!/bin/sh\nexec sleep 30\n")
    File.chmod!(ps, 0o755)
    started = System.monotonic_time(:millisecond)

    {_, 0} = pass(dir, out, [{"LAGRANGE_PS", ps}, {"LAGRANGE_HEALTH_STEP_SECONDS", "1"}])

    assert System.monotonic_time(:millisecond) - started < 10_000
    assert File.read!(Path.join(out, "unread-host.txt")) =~ "builds host: timed out after 1 s"
    assert File.exists?(Path.join(out, "heartbeat.txt"))
  end
end
