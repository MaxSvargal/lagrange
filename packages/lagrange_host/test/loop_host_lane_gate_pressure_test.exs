# protects: deployment/FR-1586/S1 to S4, a lane-gate claim is admitted by CPU pressure `some avg60` and by
# MemAvailable less the growth still due of the admitted runs against the run's expected peak plus the reserve, and
# falls back to the idle floor and the load ceiling only when the pressure file cannot be read; an attached landing
# with --wait waits out the pressure, bounded, while lane claims yield to it (coding-loop/FR-2229/S1 to S3)
defmodule LagrangeHost.LoopHostLaneGatePressureTest do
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
  esac
  shift
done
echo "systemd-run $*" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    echo "systemctl $*" >> "$STUB_LOG"
    if [ "$1" = --user ] && [ "$2" = show ] && [ "$4" = MemoryCurrent ]; then
      cat "$STUB_UNITS/$6.mem" 2>/dev/null || echo '[not set]'
    fi
    exit 0
    """
  }

  @mb 1024 * 1024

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
    File.mkdir_p!(Path.join(dir, "units"))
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

  defp pressure(dir, avg10, avg60) do
    File.write!(
      Path.join(dir, "pressure"),
      "some avg10=#{avg10} avg60=#{avg60} avg300=10.00 total=123456\n" <>
        "full avg10=0.00 avg60=0.00 avg300=0.00 total=0\n"
    )
  end

  defp meminfo(dir, available_mb) do
    File.write!(
      Path.join(dir, "meminfo"),
      "MemTotal:       65536000 kB\nMemFree:         1024000 kB\n" <>
        "MemAvailable:   #{available_mb * 1024} kB\n"
    )
  end

  defp peaks(dir, rows) do
    File.mkdir_p!(logs(dir))

    File.write!(
      Path.join(logs(dir), "runs.tsv"),
      Enum.map_join(rows, fn {gate, peak} ->
        Enum.join(["1764900000", "demo", gate, "t", "0", peak, "-", "10", "20"], "\t") <> "\n"
      end)
    )
  end

  defp admitted(dir, gate, peak_mb, unit, current_mb) do
    at = Path.join(logs(dir), "lane-gate-demo-cost/admitted")
    File.mkdir_p!(at)
    File.write!(Path.join(at, "a"), "#{gate} 0 #{System.pid()} #{peak_mb} #{unit}\n")
    File.write!(Path.join([dir, "units", unit <> ".mem"]), "#{current_mb * @mb}\n")
  end

  defp entry(dir, load, extra, args) do
    File.write!(Path.join(dir, "loadavg"), load <> " 3/900 1234\n")

    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle(dir) | args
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
              {"STUB_UNITS", Path.join(dir, "units")},
              {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
              {"LAGRANGE_LANE_GATE_PRESSURE", Path.join(dir, "pressure")},
              {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
              {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
            ],
          &elem(&1, 0)
        )
    )
  end

  @tag scenario: "deployment/FR-1586/S1"
  test "a busy-looking load with idle CPU admits a precommit", %{tmp_dir: dir} do
    pressure(dir, "30.00", "12.40")
    meminfo(dir, 30 * 1024)

    {out, 0} = entry(dir, "134.00 120.00 90.00", [], [])

    assert out =~ "precommit ran", out
    refute out =~ "the host is busy", out
  end

  @tag scenario: "deployment/FR-1586/S2"
  test "pressure over the bound refuses", %{tmp_dir: dir} do
    pressure(dir, "5.00", "23.80")
    meminfo(dir, 30 * 1024)

    {out, 75} = entry(dir, "134.00 120.00 90.00", [], [])

    assert out =~ "cpu pressure 23.80 at or over the bound 20 (some avg60); the host is busy", out
    refute started?(dir), out
  end

  @tag scenario: "deployment/FR-1586/S3"
  test "a heavy run waits for its peak", %{tmp_dir: dir} do
    pressure(dir, "5.00", "5.00")

    peaks(
      dir,
      [{"prepush", "9999"}, {"prepush", "3000"}, {"prepush", "4500"}, {"precommit", "9000"}] ++
        Enum.map(~w(4000 1200 4100), &{"prepush", &1})
    )

    admitted(dir, "precommit", 20_600, "lagrange-lane-gate-demo-2", 8000)

    meminfo(dir, 20_000)
    {out, 75} = entry(dir, "5.00 5.00 5.00", [], ["prepush"])

    assert out =~
             "MemAvailable 20000 MB less 12600 MB still due to admitted runs leaves 7400 MB, " <>
               "under the peak 4500 MB of demo prepush plus the reserve 4096 MB; the host is busy",
           out

    refute started?(dir), out

    meminfo(dir, 24_000)
    {out, 0} = entry(dir, "5.00 5.00 5.00", [], ["prepush"])
    assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
    refute out =~ "the host is busy", out
  end

  @tag scenario: "deployment/FR-1586/S3"
  test "a run with no recorded peak counts its gate's fallback peak", %{tmp_dir: dir} do
    pressure(dir, "5.00", "5.00")
    meminfo(dir, 10_000)

    {out, 75} = entry(dir, "5.00 5.00 5.00", [], [])

    assert out =~
             "MemAvailable 10000 MB less 0 MB still due to admitted runs leaves 10000 MB, " <>
               "under the peak 6144 MB of demo precommit plus the reserve 4096 MB; the host is busy",
           out

    refute started?(dir), out
  end

  @tag scenario: "deployment/FR-1586/S5"
  test "a run whose gate is new counts the peaks of its kind", %{tmp_dir: dir} do
    pressure(dir, "5.00", "5.00")
    meminfo(dir, 4_500)
    # The floor under every claim (FR-9337) is off, so the peak decides.
    env = [{"LANE_GATE_MEM_FLOOR_MB", "1"}]
    spec = &Base.url_encode64("c:.\0h:#{&1}\0a:test\0a:test/#{&1}_test.exs\0")

    row =
      &(Enum.join(["1764900000", "demo", &1, "t", "0", &2, "-", "10", "20", "1", "0", &3], "\t") <>
          "\n")

    old = for n <- 1..12, do: row.("mix:" <> spec.(n), "#{500 + n}", "mix test")
    dear = for n <- 1..12, do: row.("mix:c#{n}", "7000", "mix compile")

    File.mkdir_p!(logs(dir))
    # under ten of its kind: the light runs of the repository, the dear ones among them (FR-12301)
    File.write!(Path.join(logs(dir), "runs.tsv"), [Enum.take(old, 9), dear])

    {out, 75} = entry(dir, "5.00 5.00 5.00", env, ["mix:" <> spec.("new")])
    assert out =~ "under the peak 7000 MB of demo mix:", out

    File.write!(Path.join(logs(dir), "runs.tsv"), [old, dear])
    {out, 75} = entry(dir, "5.00 5.00 5.00", env, ["mix:" <> spec.("new")])
    assert out =~ "leaves 4500 MB, under the peak 512 MB of demo mix:", out
  end

  defp land_waiting(dir) do
    LagrangeTestKit.Within.until(
      fn -> Path.wildcard(Path.join(logs(dir), "lane-gate-demo-land-wait/*")) != [] end,
      timeout: 60_000,
      label: "a waiting landing"
    )
  end

  @land ["precommit", "--class", "land", "--urgent", "--wait"]

  @tag scenario: "coding-loop/FR-2229/S1"
  test "a landing with --wait waits out the pressure while lane claims yield", %{tmp_dir: dir} do
    pressure(dir, "5.00", "20.37")
    meminfo(dir, 30 * 1024)
    env = [{"LANE_GATE_POLL_S", "1"}]

    land = Task.async(fn -> entry(dir, "5.00 5.00 5.00", env, @land) end)
    land_waiting(dir)

    {out, 75} = entry(dir, "5.00 5.00 5.00", env, ["precommit"])
    assert out =~ "a landing check waits for the next free seat and goes first", out

    pressure(dir, "5.00", "12.00")
    {out, 0} = Task.await(land, 120_000)

    assert out =~
             "cpu pressure 20.37 at or over the bound 20 (some avg60); the host is busy; " <>
               "place 1, this landing check waits for the host",
           out

    assert out =~ "precommit ran", out
    assert Path.wildcard(Path.join(logs(dir), "lane-gate-demo-land-wait/*")) == []
  end

  @tag scenario: "coding-loop/FR-2229/S2"
  test "the landing's wait for the host is bounded", %{tmp_dir: dir} do
    pressure(dir, "5.00", "20.37")
    meminfo(dir, 30 * 1024)
    env = [{"LANE_GATE_POLL_S", "1"}, {"LANE_GATE_LOAD_WAIT_S", "2"}]

    {out, 75} = entry(dir, "5.00 5.00 5.00", env, @land)

    assert out =~ "place 1, this landing check waits for the host", out

    assert out =~
             "waited 2 s for the host; cpu pressure 20.37 at or over the bound 20 (some avg60); the host is busy",
           out

    refute started?(dir), out
    assert Path.wildcard(Path.join(logs(dir), "lane-gate-demo-land-wait/*")) == []
  end

  @tag scenario: "coding-loop/FR-2229/S3"
  test "a landing without --wait and a lane claim with it are refused at once", %{tmp_dir: dir} do
    pressure(dir, "5.00", "20.37")
    meminfo(dir, 30 * 1024)

    for args <- [["precommit", "--class", "land", "--urgent"], ["precommit", "--wait"]] do
      {out, 75} = entry(dir, "5.00 5.00 5.00", [], args)

      assert out =~ "cpu pressure 20.37 at or over the bound 20 (some avg60); the host is busy",
             out

      refute out =~ "waits for the host", out
    end

    refute started?(dir)
  end

  @tag scenario: "deployment/FR-1586/S4"
  test "no pressure file falls back to the load rule", %{tmp_dir: dir} do
    meminfo(dir, 30 * 1024)

    {out, 75} =
      entry(
        dir,
        "30.00 25.00 20.00",
        [{"STUB_CORES", "32"}, {"LAGRANGE_LANE_GATE_PRESSURE", Path.join(dir, "no-pressure")}],
        []
      )

    assert out =~ "2 idle cores of 32, below the floor of 4 (load 30.00", out
    assert out =~ "; the host is busy", out
    refute started?(dir), out
  end
end
