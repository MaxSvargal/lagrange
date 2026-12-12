# protects: deployment/FR-9174/S1 to S5, a lane-gate claim is admitted by measured resources: the memory pressure
# full avg10 under its bound, MemAvailable over the run's peak plus the reserve, and the idle cores of two /proc/stat
# readings, steal busy, less the cores still due to admitted runs over the run's weight, a light landing's weight at
# most its floor
defmodule LagrangeHost.LoopHostLaneGateMeasuredTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* in $(pwd)" >> "$STUB_LOG"
    [ "$1" = precommit ] && echo "precommit ran"
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo 64
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
echo "systemd-run $*" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    if [ "$1" = --user ] && [ "$2" = show ] && [ "$4" = CPUUsageNSec ]; then
      cat "$STUB_UNITS/$6.cpu" 2>/dev/null || echo '[not set]'
    elif [ "$1" = --user ] && [ "$2" = show ]; then
      echo '[not set]'
    fi
    exit 0
    """
  }

  @peak_and_reserve 6144 + 4096

  defp converge(dir) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.write!(Path.join(dir, "log"), "")
    File.mkdir_p!(Path.join(dir, "units"))
    File.write!(Path.join(dir, "loadavg"), "134.00 120.00 90.00 3/900 1234\n")
    File.write!(Path.join(dir, "pressure"), "some avg10=40.00 avg60=35.00 avg300=30.00 total=1\n")
    %{tmp_dir: dir}
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp started?(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.contains?("systemd-run ")

  defp bundle(dir) do
    path = Path.join(dir, "tree.bundle")
    if File.exists?(path), do: path, else: bundle(dir, path)
  end

  defp bundle(dir, path) do
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{Path.join(dir, "srv/git/demo.git")} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    git(["bundle", "create", path, "#{base}..refs/lane-gate/t"], cd: lane)
    path
  end

  # Two `cpu` lines 6400 ticks apart on 64 vCPUs: one idle tick is one hundredth of a core.
  defp host(dir, idle: idle, steal: steal, available_mb: available, full: full) do
    File.write!(Path.join(dir, "stat1"), "cpu  0 0 0 0 0 0 0 0 0 0\n")

    File.write!(
      Path.join(dir, "stat2"),
      "cpu  #{6400 - idle - steal} 0 0 #{idle} 0 0 0 #{steal} 0 0\n"
    )

    File.write!(
      Path.join(dir, "memory"),
      "some avg10=#{full} avg60=0.00 avg300=0.00 total=1\nfull avg10=#{full} avg60=0.00 avg300=0.00 total=1\n"
    )

    File.write!(
      Path.join(dir, "meminfo"),
      "MemTotal:       65536000 kB\nMemAvailable:   #{available * 1024} kB\n"
    )
  end

  defp admitted(dir, gate, cost, unit, cpu_s, age_s) do
    at = Path.join(logs(dir), "lane-gate-demo-cost/admitted")
    File.mkdir_p!(at)
    file = Path.join(at, "a")
    File.write!(file, "#{gate} #{cost} #{System.pid()} 0 #{unit}\n")
    File.touch!(file, System.os_time(:second) - age_s)
    File.write!(Path.join([dir, "units", unit <> ".cpu"]), "#{cpu_s * 1_000_000_000}\n")
  end

  defp env(dir) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_UNITS", Path.join(dir, "units")},
      {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
      {"LAGRANGE_LANE_GATE_PRESSURE", Path.join(dir, "pressure")},
      {"LAGRANGE_LANE_GATE_MEM_PRESSURE", Path.join(dir, "memory")},
      {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
      {"LAGRANGE_LANE_GATE_STAT", Path.join(dir, "stat1") <> ":" <> Path.join(dir, "stat2")},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp entry(dir, args) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle(dir) | args
      ],
      stderr_to_stdout: true,
      env: env(dir)
    )
  end

  defp admission(dir, gate) do
    System.cmd(Path.join(dir, "bin/lagrange-lane-gate"), ["demo", "admission", gate],
      stderr_to_stdout: true,
      env: env(dir)
    )
  end

  @tag scenario: "deployment/FR-9174/S1"
  test "idle cores over the weight admit a precommit whatever the CPU pressure and the load", %{
    tmp_dir: dir
  } do
    host(dir, idle: 3200, steal: 0, available_mb: 30_000, full: "0.00")

    {out, 0} = entry(dir, [])

    assert out =~ "precommit ran", out
    refute out =~ "the host is busy", out
  end

  @tag scenario: "deployment/FR-9174/S2"
  test "memory pressure at the bound refuses before anything starts", %{tmp_dir: dir} do
    host(dir, idle: 6400, steal: 0, available_mb: 60_000, full: "5.00")

    {out, 75} = entry(dir, [])

    assert out =~ "memory pressure 5.00 at or over the bound 5 (full avg10); the host is busy",
           out

    refute started?(dir), out
  end

  @tag scenario: "deployment/FR-9174/S3"
  test "stolen ticks and the cores still due to an admitted run hold a claim back", %{
    tmp_dir: dir
  } do
    host(dir, idle: 2240, steal: 2240, available_mb: 30_000, full: "0.00")
    admitted(dir, "prepush", 20, "lagrange-lane-gate-demo-2", 0, 100)

    {out, 75} = entry(dir, [])

    assert out =~
             "22.40 idle cores of 64 vCPUs less 20 still due to admitted runs, " <>
               "under the weight 4 of demo precommit; the host is busy",
           out

    refute started?(dir), out

    admitted(dir, "prepush", 20, "lagrange-lane-gate-demo-2", 1500, 100)
    {out, 0} = entry(dir, [])
    assert out =~ "precommit ran", out
  end

  @tag scenario: "deployment/FR-9174/S4"
  test "a light landing needs only its floor of idle cores", %{tmp_dir: dir} do
    host(dir, idle: 300, steal: 0, available_mb: 30_000, full: "0.00")

    {out, 75} = entry(dir, [])

    assert out =~
             "3.00 idle cores of 64 vCPUs less 0 still due to admitted runs, under the weight 4 of demo precommit",
           out

    {out, 0} = entry(dir, ["--class", "land", "--urgent"])
    assert out =~ "precommit ran", out
  end

  @tag scenario: "deployment/FR-9174/S5"
  property "the admission admits exactly when all three readings leave room", %{tmp_dir: dir} do
    check all(
            idle <- integer(0..6400),
            steal <- integer(0..6400),
            available <- integer(0..30_000),
            full <- integer(0..1000),
            max_runs: 25
          ) do
      steal = min(steal, 6400 - idle)
      full = :io_lib.format("~.2f", [full / 100]) |> to_string()
      host(dir, idle: idle, steal: steal, available_mb: available, full: full)

      admit? =
        String.to_float(full) < 5 and available >= @peak_and_reserve and idle >= 400

      {out, status} = admission(dir, "precommit")

      assert status == if(admit?, do: 0, else: 75), out
      assert out =~ ~r/^(admit|wait) precommit/, out
    end
  end
end
