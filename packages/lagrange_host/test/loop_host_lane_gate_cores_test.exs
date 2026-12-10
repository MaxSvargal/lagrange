# protects: deployment/FR-538/S1 to S3, the lane-gate entry counts a host's effective cores, nproc less the share
# of the wanted ticks stolen between two `/proc/stat` readings, or the set cores, in its load ceiling and idle floor
defmodule LagrangeHost.LoopHostLaneGateCoresTest do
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
echo 32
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
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
exit 0
|
  }

  # `cpu` lines of /proc/stat: user nice system idle iowait irq softirq steal guest guest_nice.
  @first "cpu  100000 50000 40000 900000 1000 0 3000 200000 0 0\n"
  @stolen "cpu  102870 51578 41386 904547 1034 0 3124 207143 0 0\n"
  @thin "cpu  100100 50000 40050 909800 1000 0 3000 200050 0 0\n"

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
    File.write!(Path.join(dir, "stat.1"), @first)
    File.write!(Path.join(dir, "stat.2"), @stolen)
    %{tmp_dir: dir}
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  defp started?(dir),
    do:
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.any?(&(&1 =~ ~r/^(systemd-run|mix) /))

  defp seat_taken?(dir),
    do: File.exists?(Path.join(home(dir), "loops/logs/lane-gate-demo-1.lock"))

  # A lane tree bundled as BASE..TREE, the way the workstation sends it.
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
        extra ++
          [
            {"HOME", home(dir)},
            {"GIT_CONFIG_GLOBAL", "/dev/null"},
            {"GIT_CONFIG_SYSTEM", "/dev/null"},
            {"STUB_HOMES", Path.join(dir, "homes")},
            {"STUB_LOG", Path.join(dir, "log")},
            {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
            {"LAGRANGE_LANE_GATE_STAT",
             Path.join(dir, "stat.1") <> ":" <> Path.join(dir, "stat.2")},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
    )
  end

  @tag scenario: "deployment/FR-538/S1"
  test "a prepush on a stolen host is refused against its effective cores", %{tmp_dir: dir} do
    {out, 75} = entry(dir, "30.00 25.00 20.00", [], ["prepush"])

    assert out =~
             "load 25.00 at or over the ceiling 21 of 14 effective cores (32 vCPUs, 54% stolen); the host is busy",
           out

    refute seat_taken?(dir), out
    refute started?(dir), out
  end

  @tag scenario: "deployment/FR-538/S2"
  test "a precommit's idle cores are the effective cores less the load", %{tmp_dir: dir} do
    {out, 0} = entry(dir, "9.00 8.00 7.00", [], [])
    assert out =~ "precommit ran", out

    File.write!(Path.join(dir, "log"), "")
    {out, 75} = entry(dir, "11.00 8.00 7.00", [], [])

    assert out =~
             "3 idle cores of 14, below the floor of 4 (LANE_GATE_FLOOR, load 11.00; 14 effective cores of 32 vCPUs, 54% stolen)",
           out

    refute started?(dir), out
  end

  @tag scenario: "deployment/FR-538/S3"
  test "set cores skip the sample, and a thin sample steals nothing", %{tmp_dir: dir} do
    settings = Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
    File.write!(settings, "LANE_GATE_LOAD_CORES=17\n", [:append])
    {out, 0} = entry(dir, "30.00 25.00 20.00", [], ["prepush"])
    assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
    refute out =~ "the host is busy", out

    File.write!(settings, "LANE_GATE_LOAD_CORES=0\n", [:append])
    File.write!(Path.join(dir, "stat.2"), @thin)
    {out, 0} = entry(dir, "30.00 25.00 20.00", [], ["prepush"])
    assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
    refute out =~ "the host is busy", out

    File.write!(Path.join(dir, "log"), "")
    {out, 75} = entry(dir, "50.00 48.00 40.00", [], ["prepush"])
    assert out =~ "ceiling 48 of 32 effective cores (32 vCPUs, 0% stolen)", out
  end
end
