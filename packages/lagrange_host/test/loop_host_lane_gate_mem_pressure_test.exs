# protects: deployment/FR-2638/S1 a lane-gate claim is refused with 75, starting nothing, while memory pressure
# `full avg10` is over LANE_GATE_MEM_PRESSURE (10, rendered by the role) and admitted at the bound; deployment/FR-2638/S2
# a heavy claim with --wait waits in the heavy queue while memory is pressed and runs once it falls, bounded by
# LANE_GATE_LOAD_WAIT_S; deployment/FR-2638/S3 a run slowed at its own memory cap holds back no other claim, memory pressed
# past it does; deployment/FR-9391/S2 a landing's run is ended after a lane's; deployment/FR-9392/S1 to S3
# a claim is refused, and a heavy claim with --wait waits, while lagrange-runs.slice has no room for its peak
# beside the growth its loops, answers and lanes still owe, testing/FR-12282/S2 that of idle loops as far as it can come at once
defmodule LagrangeHost.LoopHostLaneGateMemPressureTest do
  use ExUnit.Case, async: true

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
    [ "$1" = gatehouse.heavy ] && echo "heavy runs $*"
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-64}"
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --property=*) echo "property ${1#--property=}" >> "$STUB_LOG" ;;
  esac
  shift
done
echo "systemd-run $*" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    echo "systemctl $*" >> "$STUB_LOG"
    case "$*" in *"ControlGroup --value lagrange-runs.slice") echo /m.slice/lagrange-runs.slice ;; esac
    exit 0
    """
  }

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
    File.write!(Path.join(dir, "loadavg"), "5.00 5.00 5.00 3/900 1234\n")
    cpu(dir)
    meminfo(dir)
    %{tmp_dir: dir}
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp started?(dir),
    do:
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.any?(&(&1 =~ ~r/^(systemd-run|mix) /))

  defp bundle(dir) do
    path = Path.join(dir, "tree.bundle")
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

  defp cpu(dir) do
    File.write!(
      Path.join(dir, "pressure"),
      "some avg10=1.00 avg60=1.00 avg300=1.00 total=1\n" <>
        "full avg10=0.00 avg60=0.00 avg300=0.00 total=0\n"
    )
  end

  defp meminfo(dir) do
    File.write!(
      Path.join(dir, "meminfo"),
      "MemTotal:       65536000 kB\nMemFree:         1024000 kB\nMemAvailable:   40960000 kB\n"
    )
  end

  defp memory(dir, full_avg10) do
    File.write!(
      Path.join(dir, "mem_pressure"),
      "some avg10=50.00 avg60=40.00 avg300=30.00 total=9\n" <>
        "full avg10=#{full_avg10} avg60=39.00 avg300=20.00 total=7\n"
    )
  end

  defp entry(dir, extra, args) do
    saved = Path.join(dir, "tree.bundle")
    path = if File.exists?(saved), do: saved, else: bundle(dir)

    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        path | args
      ],
      stderr_to_stdout: true,
      env:
        Enum.uniq_by(
          extra ++
            [
              {"HOME", home(dir)},
              {"GIT_CONFIG_GLOBAL", "/dev/null"},
              {"GIT_CONFIG_SYSTEM", "/dev/null"},
              {"STUB_HOMES", Path.join(dir, "homes")},
              {"STUB_LOG", Path.join(dir, "log")},
              {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
              {"LAGRANGE_LANE_GATE_PRESSURE", Path.join(dir, "pressure")},
              {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
              {"LAGRANGE_LANE_GATE_MEM_PRESSURE", Path.join(dir, "mem_pressure")},
              {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
            ],
          &elem(&1, 0)
        )
    )
  end

  @tag scenario: "deployment/FR-2638/S1"
  test "S1 memory pressure over the bound refuses, at the bound it runs", %{tmp_dir: dir} do
    settings = File.read!(Path.join(home(dir), ".config/lagrange/lane-gate-demo.env"))
    assert settings =~ "LANE_GATE_MEM_PRESSURE=10\n", settings

    memory(dir, "39.12")
    {out, 75} = entry(dir, [], [])

    assert out =~ "memory pressure 39.12 over the bound 10 (full avg10); the host is busy", out
    refute started?(dir), out

    memory(dir, "10.00")
    {out, 0} = entry(dir, [], [])

    assert out =~ "precommit ran", out
    refute out =~ "the host is busy", out
    log = File.read!(Path.join(dir, "log"))
    assert log =~ "property OOMScoreAdjust=500", log

    refute log =~ "ManagedOOMPreference", log
  end

  @tag scenario: "deployment/FR-9391/S2"
  test "S2 a landing's run is ended after a lane's", %{tmp_dir: dir} do
    memory(dir, "0.00")
    {out, 0} = entry(dir, [], ["precommit", "--class=land"])

    log = File.read!(Path.join(dir, "log"))
    assert log =~ "property OOMScoreAdjust=400", out
    assert log =~ "property ManagedOOMPreference=avoid", out
  end

  # A run of the slice under its own memory.high of 7000 MB, `used` MB in use.
  defp unit(dir, used, full_avg10) do
    env = slice(dir, 20_000)
    group = Path.join(dir, "cgroup/m.slice/lagrange-runs.slice/lane-a.service")
    File.mkdir_p!(group)
    File.write!(Path.join(group, "memory.high"), "#{7000 * 1_048_576}\n")
    File.write!(Path.join(group, "memory.max"), "#{8000 * 1_048_576}\n")
    File.write!(Path.join(group, "memory.current"), "#{used * 1_048_576}\n")

    File.write!(
      Path.join(group, "memory.pressure"),
      "some avg10=60.00 avg60=60.00 avg300=60.00 total=9\n" <>
        "full avg10=#{full_avg10} avg60=50.00 avg300=50.00 total=7\n"
    )

    env
  end

  @tag scenario: "deployment/FR-2638/S3"
  test "S3 a run at its own memory cap holds back no other claim", %{tmp_dir: dir} do
    memory(dir, "15.68")
    {out, 0} = entry(dir, [unit(dir, 7100, "53.53")], [])
    assert out =~ "precommit ran", out

    # The next claims ask for a run, not for the verdict this one left (deployment/FR-1680).
    File.rm_rf!(Path.join(logs(dir), "lane-gate-demo-green"))
    File.write!(Path.join(dir, "log"), "")
    {out, 75} = entry(dir, [unit(dir, 5000, "53.53")], [])
    assert out =~ "memory pressure 15.68 over the bound 10 (full avg10); the host is busy", out
    refute started?(dir), out

    {out, 75} = entry(dir, [unit(dir, 7100, "12.00")], [])
    assert out =~ "memory pressure 15.68 over the bound 10 (full avg10); the host is busy", out
    refute started?(dir), out
  end

  # The run slice under 40000 MB of memory.high, `used` MB in use, 1000 MB of that inactive file cache.
  defp slice(dir, used) do
    group = Path.join(dir, "cgroup/m.slice/lagrange-runs.slice")
    File.mkdir_p!(group)
    File.write!(Path.join(group, "memory.high"), "#{40_000 * 1_048_576}\n")
    File.write!(Path.join(group, "memory.max"), "max\n")
    File.write!(Path.join(group, "memory.current"), "#{used * 1_048_576}\n")
    File.write!(Path.join(group, "memory.stat"), "anon 1\ninactive_file #{1000 * 1_048_576}\n")
    {"LAGRANGE_LANE_GATE_CGROUP_ROOT", Path.join(dir, "cgroup")}
  end

  @tag scenario: "deployment/FR-9392/S1"
  test "S1 a run slice without room for the peak refuses, with room it runs", %{tmp_dir: dir} do
    memory(dir, "0.00")
    {out, 75} = entry(dir, [slice(dir, 30_857)], [])

    assert out =~
             "lagrange-runs.slice has 10143 MB of its 40000 MB less the reserve 4000 MB and 0 MB still due " <>
               "to admitted runs, under the 6144 MB of demo precommit; the host is busy",
           out

    refute started?(dir), out

    {out, 0} = entry(dir, [slice(dir, 30_856)], [])
    assert out =~ "precommit ran", out
  end

  # {units of the slice with the anonymous MB each holds, MB still due}, the first rows of `Gatehouse.HeavyRun.RoomGroupTest`
  @idle ~w(beam.smp erl_child_setup)
  @client @idle ++ ~w(bash sleep ssh tee)

  @growth [
    {[{"lagrange-loop-1", 100}], 1436},
    {[{"lagrange-loop-1", 4000}, {"lagrange-answer-1", 4000}, {"lagrange-answer-2", 100}], 3900},
    {[{"lagrange-loop-1", 100}, {"lagrange-loop-2", 100}, {"lagrange-answer-1", 100}], 1436},
    {[
       {"lagrange-loop-1", 2000},
       {"lagrange-loop-2", 100},
       {"lagrange-loop-3", 100},
       {"lagrange-loop-4", 100}
     ], 2 * 1436},
    # 1469 + 1436 + 1386 + 1306 + 1236 less the reserve
    {[
       {"lagrange-loop-1", 67},
       {"lagrange-loop-2", 100},
       {"lagrange-loop-3", 150},
       {"lagrange-loop-4", 230},
       {"lagrange-answer-1", 300}
     ], 2833},
    {[{"lagrange-loop-1", 0}, {"lane-a", 42}, {"lane-b", 1211}, {"lane-c", 1607}], 1169},
    # a loop that waits runs its VM and a poll; a VM alone, any other process, or none to read, is a turn
    {[{"lagrange-loop-1", 130, @client}, {"lagrange-answer-1", 148, @client ++ ["flock"]}], 0},
    {[
       {"lagrange-loop-1", 67, @client},
       {"lagrange-loop-2", 100, @client ++ ["claude"]},
       {"lagrange-loop-3", 150, @client},
       {"lagrange-loop-4", 230, @client},
       {"lagrange-answer-1", 300, @client}
     ], 1436},
    {[{"lagrange-loop-1", 100, @client ++ ["beam.smp"]}], 1436},
    {[{"lagrange-loop-1", 100, @client ++ [nil]}], 1436},
    {[{"lagrange-loop-1", 100, @idle}], 1436},
    {[{"lagrange-loop-1", 100, @client -- ["sleep"]}], 1436},
    {[{"lane-a", 42, @client}, {"lane-b", 1211, []}, {"lane-c", 1607, []}], 1169}
  ]

  @tag scenario: "deployment/FR-9392/S3"
  test "S3 the growth the slice's loops, answers and lanes still owe is no room", %{tmp_dir: dir} do
    memory(dir, "0.00")

    for {units, due} <- @growth do
      group = Path.join(dir, "cgroup/m.slice/lagrange-runs.slice")
      env = slice(dir, 30_857 - due)
      proc = Path.join(dir, "proc")

      for {unit, i} <- Enum.with_index(units) do
        at = Path.join(group, elem(unit, 0) <> ".service")
        File.mkdir_p!(at)
        File.write!(Path.join(at, "memory.stat"), "anon #{elem(unit, 1) * 1_048_576}\n")

        if tuple_size(unit) == 3 do
          names = unit |> elem(2) |> Enum.with_index(100 * (i + 1))
          File.write!(Path.join(at, "cgroup.procs"), Enum.map(names, &"#{elem(&1, 1)}\n"))

          for {name, pid} <- names, name do
            File.mkdir_p!(Path.join(proc, "#{pid}"))
            File.write!(Path.join(proc, "#{pid}/comm"), "#{name}\n")
          end
        end
      end

      {out, 75} = entry(dir, [env, {"LANE_GATE_PROC_ROOT", proc}], [])
      assert out =~ "less the reserve 4000 MB and #{due} MB still due to admitted runs", out
      refute started?(dir), out
      File.rm_rf!(group)
      File.rm_rf!(proc)
    end
  end

  @tag scenario: "deployment/FR-9392/S2"
  test "S2 a heavy run with --wait waits for room in the run slice", %{tmp_dir: dir} do
    memory(dir, "0.00")
    env = [slice(dir, 40_000), {"LANE_GATE_POLL_S", "1"}]

    run = Task.async(fn -> entry(dir, env, ["prepush", "--wait", "--grant=orchestrator"]) end)
    waiting(dir)
    refute started?(dir)

    slice(dir, 10_000)
    {out, 0} = Task.await(run, 120_000)
    assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
  end

  defp waiting(dir) do
    LagrangeTestKit.Within.until(
      fn -> Path.wildcard(Path.join(logs(dir), "lane-gate-demo-cost/waiting/*")) != [] end,
      timeout: 60_000,
      label: "a heavy run waiting on memory"
    )
  end

  @tag scenario: "deployment/FR-2638/S2"
  test "S2 a heavy run with --wait waits out memory pressure, then runs", %{tmp_dir: dir} do
    memory(dir, "25.00")
    env = [{"LANE_GATE_POLL_S", "1"}]

    run = Task.async(fn -> entry(dir, env, ["prepush", "--wait", "--grant=orchestrator"]) end)
    waiting(dir)
    refute started?(dir)

    memory(dir, "2.00")
    {out, 0} = Task.await(run, 120_000)

    assert out =~
             "place 1, memory pressure 25.00 over the bound 10 (full avg10); " <>
               "the run waits in the heavy queue",
           out

    assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
  end

  @tag scenario: "deployment/FR-2638/S2"
  test "S2 the heavy run's wait on memory is bounded", %{tmp_dir: dir} do
    memory(dir, "25.00")
    env = [{"LANE_GATE_POLL_S", "1"}, {"LANE_GATE_LOAD_WAIT_S", "2"}]

    {out, 75} = entry(dir, env, ["prepush", "--wait", "--grant=orchestrator"])

    assert out =~ "waited 2 s in the heavy queue on the memory pressure; the host is busy", out
    refute started?(dir), out
  end
end
