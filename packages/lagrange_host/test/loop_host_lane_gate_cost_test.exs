# protects: testing/FR-1586/S1 to S3, every lane-gate run that started a unit records its peak, anon at the peak, CPU
# and wall in its log and runs.tsv; deployment/FR-9335 the row's wait and OOM columns and the `stats` summary;
# deployment/FR-9336 a lane run stops at its first red; deployment/FR-9337 a lane claim waits under the memory floor or
# swap traffic; deployment/FR-9338 a collected seat unit is never stopped
defmodule LagrangeHost.LoopHostLaneGateCostTest do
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
    echo "mix $* KEEP_GOING=${GATEHOUSE_KEEP_GOING:-} FIRST_RED=${GATEHOUSE_PRECOMMIT_FIRST_RED:-}" >> "$STUB_LOG"
    [ "$1" = precommit ] || exit 0
    G="$STUB_CGROOT$STUB_CG"
    mkdir -p "$G"
    [ -z "$STUB_PEAK" ] || echo "$STUB_PEAK" > "$G/memory.peak"
    [ -z "$STUB_USEC" ] || echo "usage_usec $STUB_USEC" > "$G/cpu.stat"
    [ -z "$STUB_OOM" ] || echo "oom_kill $STUB_OOM" > "$G/memory.events"
    for s in $STUB_SAMPLES; do
      echo "${s%:*}" > "$G/memory.current"
      echo "anon ${s#*:}" > "$G/memory.stat"
      sleep 2
    done
    echo "precommit ran"
    sleep "${STUB_SLEEP:-0}"
    exit "${STUB_EXIT:-0}"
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
    echo "systemctl $*" >> "$STUB_LOG"
    case "$2" in
      list-units) [ "$3" != --all ] || [ -e "$STUB_UNITS/${6%.service}.gone" ] || echo "$6 loaded active running x" ;;
      show) [ "$4" != ControlGroup ] || echo "$STUB_CG" ;;
    esac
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
        "lagrange_loop_lane_gate_max_seconds" => %{"precommit" => 12, "heavy" => 14_400},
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
    File.mkdir_p!(Path.join(dir, "cg"))
    File.write!(Path.join(dir, "loadavg"), "0.50 0.50 0.50 1/100 1\n")
    File.write!(Path.join(dir, "pressure"), "some avg10=1.00 avg60=1.00 avg300=1.00 total=1\n")

    File.write!(
      Path.join(dir, "memory"),
      "some avg10=0.00 avg60=0.00 avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n"
    )

    File.write!(Path.join(dir, "stat1"), "cpu  0 0 0 0 0 0 0 0 0 0\n")
    File.write!(Path.join(dir, "stat2"), "cpu  0 0 0 6400 0 0 0 0 0 0\n")
    meminfo(dir, 40_000, 8192, 8192)
    swapped(dir, 0, 0)
    %{tmp_dir: dir}
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  # The cgroup this test's processes, the stub unit among them, live in.
  defp own_cgroup do
    [_, path] = Regex.run(~r/^0::(.*)$/m, File.read!("/proc/self/cgroup"))
    path
  end

  defp swapped(dir, pages_in, pages_out) do
    File.write!(Path.join(dir, "vmstat1"), "pswpin 9000\npswpout 7000\n")

    File.write!(
      Path.join(dir, "vmstat2"),
      "pswpin #{9000 + pages_in}\npswpout #{7000 + pages_out}\n"
    )
  end

  defp meminfo(dir, available_mb, swap_total_mb, swap_free_mb),
    do:
      File.write!(
        Path.join(dir, "meminfo"),
        "MemTotal: 65536000 kB\nMemAvailable: #{available_mb * 1024} kB\n" <>
          "SwapTotal: #{swap_total_mb * 1024} kB\nSwapFree: #{swap_free_mb * 1024} kB\n"
      )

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

  defp env(dir, extra) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_UNITS", Path.join(dir, "units")},
      {"STUB_CGROOT", Path.join(dir, "cg")},
      {"STUB_CG", own_cgroup()},
      {"LANE_GATE_POLL_S", "1"},
      {"LAGRANGE_LANE_GATE_CGROUP_ROOT", Path.join(dir, "cg")},
      {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
      {"LAGRANGE_LANE_GATE_PRESSURE", Path.join(dir, "pressure")},
      {"LAGRANGE_LANE_GATE_MEM_PRESSURE", Path.join(dir, "memory")},
      {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
      {"LAGRANGE_LANE_GATE_VMSTAT", "#{dir}/vmstat1:#{dir}/vmstat2"},
      {"LAGRANGE_LANE_GATE_STAT", Path.join(dir, "stat1") <> ":" <> Path.join(dir, "stat2")},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ] ++ extra
  end

  defp entry(dir, args, extra \\ []) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle(dir) | args
      ],
      stderr_to_stdout: true,
      env: env(dir, extra)
    )
  end

  defp verb(dir, args),
    do:
      System.cmd(Path.join(dir, "bin/lagrange-lane-gate"), ["demo" | args],
        stderr_to_stdout: true,
        env: env(dir, [])
      )

  defp rows(dir) do
    case File.read(Path.join(logs(dir), "runs.tsv")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, "\t"))
      {:error, _} -> []
    end
  end

  @samples "4613734400:4188012544 3221225472:2147483648"

  @tag scenario: "testing/FR-1586/S1"
  test "a finished precommit records its cost", %{tmp_dir: dir} do
    {out, 0} =
      entry(dir, [], [
        {"STUB_PEAK", "4823449600"},
        {"STUB_USEC", "912000000"},
        {"STUB_SAMPLES", @samples}
      ])

    assert out =~
             ~r/lane-gate: seat 1 of demo precommit exit 0: peak 4600 MB, anon 3994 MB at the peak, cpu 912 s, wall \d+ s\n\z/,
           out

    assert [[_end, "demo", "precommit", tree, "0", "4600", "3994", "912", wall, wait, "-"]] =
             rows(dir)

    assert out =~ "runs tree #{tree}", out
    assert String.to_integer(wall) >= 4 and String.to_integer(wait) >= 0
  end

  @tag scenario: "testing/FR-1586/S2"
  test "a run stopped at its wall still records", %{tmp_dir: dir} do
    {out, 124} = entry(dir, [], [{"STUB_SAMPLES", @samples}, {"STUB_SLEEP", "60"}])

    assert out =~ "ran over its wall time of 12 s; stopped", out
    assert [[_, "demo", "precommit", _, "124", "4400", "3994", "-", _, _, _]] = rows(dir)
  end

  @tag scenario: "testing/FR-1586/S3"
  test "an unreadable group records dashes", %{tmp_dir: dir} do
    {out, 1} =
      entry(dir, [], [{"STUB_EXIT", "1"}, {"LAGRANGE_LANE_GATE_CGROUP_ROOT", "/nonexistent"}])

    assert out =~ "exit 1: peak - MB, anon - MB at the peak, cpu - s, wall", out
    assert [[_, "demo", "precommit", _, "1", "-", "-", "-", wall, _, "-"]] = rows(dir)
    assert wall =~ ~r/^\d+$/
  end

  @tag scenario: "deployment/FR-9335/S1"
  test "stats sums each gate kind of the repository since a time", %{tmp_dir: dir} do
    File.mkdir_p!(logs(dir))

    File.write!(Path.join(logs(dir), "runs.tsv"), """
    2026-12-13T10:00:00Z\tdemo\tfiles:a_test.exs\tt\t0\t100\t50\t10\t30\t5\t-
    2026-12-13T10:01:00Z\tdemo\tfiles:b_test.exs\tt\t1\t100\t50\t10\t90\t50\t1
    2026-12-13T10:02:00Z\tdemo\tprecommit\tt\t137\t-\t-\t-\t700\t300\t-
    2026-12-13T10:02:30Z\tdemo\tprecommit\tt\t1\t-\t-\t-\t1\t2\t-
    2026-12-12T10:02:00Z\tdemo\tprecommit\tt\t0\t-\t-\t-\t100\t1\t-
    2026-12-13T10:03:00Z\tother\tprecommit\tt\t0\t-\t-\t-\t100\t1\t-
    """)

    {out, 0} = verb(dir, ["stats", "--since", "2026-12-13"])

    assert out ==
             "lane-gate: runs of demo since 2026-12-13\n" <>
               "files: 2 runs, 50% green, run p50 30 s p95 90 s, wait p50 5 s p95 50 s, 1 OOM-killed\n" <>
               "precommit: 2 runs, 0% green, run p50 1 s p95 700 s, wait p50 2 s p95 300 s, 1 OOM-killed\n"

    {none, 0} = verb(dir, ["--stats", "--since", "2030-01-01"])
    assert none =~ "lane-gate: no run of demo recorded since 2030-01-01"
  end

  @tag scenario: "deployment/FR-9336/S1"
  test "a lane run stops at its first red", %{tmp_dir: dir} do
    {_, 0} = entry(dir, [])
    assert "mix precommit KEEP_GOING=0 FIRST_RED=1" in log_lines(dir)
  end

  @tag scenario: "deployment/FR-9336/S2"
  test "a lane run sent with --keep-going goes on past its reds", %{tmp_dir: dir} do
    {_, 0} = entry(dir, ["--keep-going"])
    assert "mix precommit KEEP_GOING=1 FIRST_RED=" in log_lines(dir)
  end

  @tag scenario: "deployment/FR-9337/S1"
  test "a lane claim waits under the memory floor and while the host swaps with little memory", %{
    tmp_dir: dir
  } do
    meminfo(dir, 4000, 8192, 8192)
    {out, 75} = verb(dir, ["admission", "precommit"])

    assert out =~ "wait precommit: MemAvailable 4000 MB under the floor 8192 MB; the host is busy",
           out

    meminfo(dir, 12_000, 8192, 0)
    swapped(dir, 157, 100)
    {out, 75} = verb(dir, ["admission", "precommit"])

    assert out =~
             "257 pages swapped in 1 s, over the bound 256, with MemAvailable 12000 MB under 16384 MB; the host is busy",
           out

    meminfo(dir, 30_000, 8192, 0)
    {out, 0} = verb(dir, ["admission", "precommit"])
    assert out =~ "admit precommit", out
  end

  @tag scenario: "deployment/FR-9337/S2"
  test "a full swap nothing reads holds no claim back, one in traffic does", %{tmp_dir: dir} do
    meminfo(dir, 13_769, 8191, 2)
    swapped(dir, 7, 0)
    File.write!(Path.join(dir, "memory"), "full avg10=1.50 avg60=1.00 avg300=1.00 total=1\n")
    {out, 0} = verb(dir, ["admission", "precommit"])
    assert out =~ "admit precommit", out

    swapped(dir, 257, 0)
    {out, 75} = verb(dir, ["admission", "precommit"])
    assert out =~ "257 pages swapped in 1 s, over the bound 256", out
  end

  @tag scenario: "deployment/FR-9338/S1"
  test "a dead holder's seat is freed without a stop of its collected unit", %{tmp_dir: dir} do
    lock = Path.join(logs(dir), "lane-gate-demo-1.lock")
    File.mkdir_p!(lock)
    File.write!(Path.join(lock, "pid"), "999999\n")
    File.write!(Path.join([dir, "units", "lagrange-lane-gate-demo-1.gone"]), "")

    {out, 0} = entry(dir, [])

    assert out =~ "lane-gate: seat 1 of demo runs tree", out
    refute "systemctl --user stop lagrange-lane-gate-demo-1" in log_lines(dir)

    assert "systemctl --user list-units --all --plain --no-legend lagrange-lane-gate-demo-1.service" in log_lines(
             dir
           )
  end
end
