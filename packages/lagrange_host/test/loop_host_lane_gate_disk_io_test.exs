# protects: deployment/FR-9362 on a rotational root disk a lane claim is refused with 75, starting nothing, while IO
# pressure `full avg60` is at or over LANE_GATE_IO_FULL (30, rendered by the role) and admitted under it; with no bound
# (another disk) and for a landing it is admitted as before; deployment/FR-9361 a seat's _build and packages/*/_build
# are links into its own directory on the build tmpfs while it has room for the last measured build plus the margin,
# else directories on disk, the least recently placed build no live seat holds is removed first, and a gone
# directory is a cold build
defmodule LagrangeHost.LoopHostLaneGateDiskIoTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @shm "/dev/shm/lagrange-lane-build-test-#{System.pid()}"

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
    "df" => ~S"""
    #!/bin/sh
    if [ -n "$STUB_EVICTEE" ] && [ -d "$STUB_EVICTEE" ]; then free=1; else free=999999999; fi
    printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\ntmpfs 999999999 0 %s 0%% /x\n' "$free"
    """,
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
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_io_rotational_root" => true,
        "lagrange_lane_build_tmpfs" => @shm
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  setup_all do
    on_exit(fn -> File.rm_rf!(@shm) end)

    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.rm_rf!(@shm)
    File.mkdir_p!(@shm)
    File.write!(Path.join(dir, "log"), "")
    File.write!(Path.join(dir, "loadavg"), "5.00 5.00 5.00 3/900 1234\n")

    File.write!(
      Path.join(dir, "pressure"),
      "some avg10=1.00 avg60=1.00 avg300=1.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n"
    )

    File.write!(
      Path.join(dir, "meminfo"),
      "MemTotal:       65536000 kB\nMemFree:         1024000 kB\nMemAvailable:   40960000 kB\n"
    )

    io(dir, "1.00")
    %{tmp_dir: dir}
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp clone(dir), do: Path.join(home(dir), "lane-gate/demo")
  defp settings(dir), do: Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
  defp seat_dir, do: Path.join(@shm, "#{user()}-demo-1")
  defp build_root(dir), do: seat_dir() <> clone(dir)

  defp io(dir, full_avg60) do
    File.write!(
      Path.join(dir, "io_pressure"),
      "some avg10=60.00 avg60=#{full_avg60} avg300=40.00 total=9\n" <>
        "full avg10=50.00 avg60=#{full_avg60} avg300=30.00 total=7\n"
    )
  end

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
    File.mkdir_p!(Path.join(lane, "packages/p"))
    File.write!(Path.join(lane, "packages/p/mix.exs"), "# a package\n")
    git(~w(add packages/p/mix.exs), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    git(["bundle", "create", path, "#{base}..refs/lane-gate/t"], cd: lane)
    path
  end

  defp entry(dir, extra \\ [], args \\ []) do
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
              {"LAGRANGE_LANE_GATE_IO_PRESSURE", Path.join(dir, "io_pressure")},
              {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
            ],
          &elem(&1, 0)
        )
    )
  end

  @tag scenario: "deployment/FR-9362/S1"
  test "S1 on a rotational disk IO pressure at the bound refuses a lane claim, under it the run goes",
       %{
         tmp_dir: dir
       } do
    assert File.read!(settings(dir)) =~ "LANE_GATE_IO_FULL=30\n"

    io(dir, "44.03")
    {out, 75} = entry(dir)
    assert out =~ "io pressure 44.03 at or over the bound 30 (full avg60); the host is busy", out
    refute started?(dir), out

    io(dir, "29.50")
    {out, 0} = entry(dir)
    assert out =~ "precommit ran", out
  end

  @tag scenario: "deployment/FR-9362/S2"
  test "S2 with no bound, and for a landing, IO pressure holds nothing", %{tmp_dir: dir} do
    io(dir, "44.03")
    {out, 0} = entry(dir, [], ["--class", "land"])
    assert out =~ "precommit ran", out

    File.write!(
      settings(dir),
      String.replace(
        File.read!(settings(dir)),
        "LANE_GATE_IO_FULL=30\n",
        "LANE_GATE_IO_FULL=''\n"
      )
    )

    {out, 0} = entry(dir)
    assert out =~ "precommit ran", out
  end

  @tag scenario: "deployment/FR-9361/S1"
  test "S1 a seat builds in its own tmpfs directory, again after the directory is gone", %{
    tmp_dir: dir
  } do
    {out, 0} = entry(dir)
    assert out =~ "lane-gate: seat 1 of demo builds in #{seat_dir()}", out

    assert File.read_link!(Path.join(clone(dir), "_build")) ==
             Path.join(build_root(dir), "_build")

    assert File.read_link!(Path.join(clone(dir), "packages/p/_build")) ==
             Path.join(build_root(dir), "packages/p/_build")

    assert File.read!(Path.join(clone(dir), "_build/../packages/p/mix.exs")) == "# a package\n"
    assert File.read!(Path.join(clone(dir), "packages/p/_build/../mix.exs")) == "# a package\n"

    assert File.read!(Path.join(home(dir), "loops/logs/lane-gate-demo-1.build-kb")) =~ ~r/^\d+\n$/

    File.rm_rf!(seat_dir())
    {out, 0} = entry(dir)
    assert out =~ "precommit ran", out
    assert File.dir?(Path.join(build_root(dir), "_build"))
  end

  @tag scenario: "deployment/FR-9361/S2"
  test "S2 with no room for the last build a seat builds on disk", %{tmp_dir: dir} do
    {_, 0} = entry(dir)
    File.write!(Path.join(home(dir), "loops/logs/lane-gate-demo-1.build-kb"), "999999999999\n")

    {out, 0} = entry(dir)
    assert out =~ "lane-gate: seat 1 of demo builds on disk:", out
    assert {:error, _} = File.read_link(Path.join(clone(dir), "_build"))
    refute File.exists?(seat_dir())
  end

  @tag scenario: "deployment/FR-9361/S3"
  test "S3 the least recently placed build no live seat holds goes first; a held one stays", %{
    tmp_dir: dir
  } do
    stale = Path.join(@shm, "#{user()}-other-1")
    File.mkdir_p!(Path.join(stale, "_build"))
    File.write!(Path.join(stale, ".holder"), Path.join(dir, "gone.lock") <> "\n")

    {out, 0} = entry(dir, [{"STUB_EVICTEE", stale}])
    assert out =~ "lane-gate: seat 1 of demo removes the build #{user()}-other-1", out
    refute File.exists?(stale)
    assert out =~ "builds in #{seat_dir()}", out

    held = Path.join(@shm, "#{user()}-other-2")
    lock = Path.join(dir, "held.lock")
    File.mkdir_p!(Path.join(held, "_build"))
    File.mkdir_p!(lock)
    File.write!(Path.join(lock, "pid"), System.pid() <> "\n")
    File.write!(Path.join(held, ".holder"), lock <> "\n")

    {out, 0} = entry(dir, [{"STUB_EVICTEE", held}])
    assert File.exists?(held)
    assert out =~ "builds on disk", out
  end
end
