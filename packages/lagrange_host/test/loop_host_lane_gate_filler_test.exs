# protects: deployment/FR-1590/S1 to S3, a lane-gate claim refused for a host reason records its wait in
# filler.waited, freezes lagrange-filler.slice (pressure or load) or stops the filler's unit (memory) and judges the
# claim again before it exits 75; a claim refused for its seats leaves the filler alone, and lagrange-filler thaws the
# slice once no claim waited for the calm
defmodule LagrangeHost.LoopHostLaneGateFillerTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @filler Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-filler")

  # `systemctl --user freeze` frees the host: it copies STUB/freed-loadavg and STUB/freed-pressure over the files the
  # entry reads; `stop` of a filler unit copies STUB/freed-meminfo. `show` answers the slice's FreezerState.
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
    [ "$1" = precommit ] && echo "gate ran"
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-16}"
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
echo "systemd-run unit=$unit" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    echo "systemctl $*" >> "$STUB_LOG"
    [ "$1" = --user ] && shift
    case "$1" in
      freeze)
        echo frozen > "$STUB/freezer"
        for f in loadavg pressure; do [ -e "$STUB/freed-$f" ] && cp "$STUB/freed-$f" "$STUB/$f"; done ;;
      thaw) echo running > "$STUB/freezer" ;;
      show) cat "$STUB/freezer" 2>/dev/null || echo running ;;
      is-active) exit 1 ;;
      stop) case "$2" in lagrange-filler-*) cp "$STUB/freed-meminfo" "$STUB/meminfo" ;; esac ;;
    esac
    exit 0
    """
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  @busy_load "41.00 41.00 40.00 3/900 1234\n"
  @calm_load "2.00 2.00 2.00 1/100 1234\n"

  defp pressure(avg60),
    do:
      "some avg10=#{avg60} avg60=#{avg60} avg300=#{avg60} total=1000\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n"

  defp meminfo(gb), do: "MemTotal:       67108864 kB\nMemAvailable:   #{gb * 1024 * 1024} kB\n"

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
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => @owner
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp filler_conf(dir), do: Path.join(home(dir), ".config/lagrange/filler.env")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp env(dir) do
    [
      {"HOME", home(dir)},
      {"STUB", dir},
      {"XDG_RUNTIME_DIR", dir},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
      {"LAGRANGE_LANE_GATE_PRESSURE", Path.join(dir, "pressure")},
      {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
      {"LAGRANGE_FILLER_PRESSURE", Path.join(dir, "pressure")},
      {"LAGRANGE_FILLER_MEMINFO", Path.join(dir, "meminfo")},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp entry(dir, bundle, gate) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle,
        gate
      ],
      stderr_to_stdout: true,
      env: env(dir)
    )
  end

  defp lane_bundle(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{mirror} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    bundle = Path.join(dir, "tree.bundle")
    git(["bundle", "create", bundle, "#{base}..refs/lane-gate/t"], cd: lane)
    bundle
  end

  defp hold(dir, n) do
    lock = Path.join(logs(dir), "lane-gate-demo-#{n}.lock")
    File.mkdir_p!(lock)
    File.write!(Path.join(lock, "pid"), System.pid() <> "\n")
    File.write!(Path.join(lock, "gate"), "precommit\n")
    File.write!(Path.join(lock, "holder"), "tree t#{n} from lane-#{n}\n")
  end

  defp filler_lines(dir),
    do:
      Enum.filter(
        log_lines(dir),
        &(&1 =~ ~r/^systemctl --user (freeze|stop lagrange-filler|thaw)/)
      )

  defp waited(dir) do
    case File.read(Path.join(logs(dir), "filler.waited")) do
      {:ok, body} -> body |> String.trim() |> String.to_integer()
      _ -> nil
    end
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_out, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.write!(Path.join(dir, "log"), "")
    File.write!(Path.join(dir, "loadavg"), @calm_load)
    File.write!(Path.join(dir, "pressure"), pressure("3.00"))
    File.write!(Path.join(dir, "meminfo"), meminfo(40))
    File.mkdir_p!(logs(dir))

    File.write!(filler_conf(dir), """
    FILLER_LOGS=#{logs(dir)}
    FILLER_CALM_S=300
    FILLER_MIRROR_ROOT=#{Path.join(dir, "srv/git")}
    FILLER_WARM=
    FILLER_PROVE=
    """)

    File.write!(
      Path.join(logs(dir), "filler.unit"),
      "lagrange-filler-warm-demo-1 warm demo abc\n"
    )

    %{tmp_dir: dir}
  end

  describe "deployment/FR-1590/S1" do
    @describetag scenario: "deployment/FR-1590/S1"

    test "pressure freezes the filler, the claim is judged again and runs, and filler.waited holds its time",
         %{
           tmp_dir: dir
         } do
      bundle = lane_bundle(dir)
      File.write!(Path.join(dir, "pressure"), pressure("23.00"))
      File.write!(Path.join(dir, "freed-pressure"), pressure("12.00"))
      File.write!(Path.join(dir, "loadavg"), @busy_load)
      File.write!(Path.join(dir, "freed-loadavg"), @calm_load)
      before = System.os_time(:second)

      {out, 0} = entry(dir, bundle, "precommit")

      assert out =~ "lane-gate: seat 1 of demo runs tree", out
      assert out =~ "gate ran", out
      assert filler_lines(dir) == ["systemctl --user freeze lagrange-filler.slice"], out
      assert waited(dir) >= before, out
      assert waited(dir) <= System.os_time(:second), out
    end
  end

  describe "deployment/FR-1590/S2" do
    @describetag scenario: "deployment/FR-1590/S2"

    test "short memory stops the filler's unit and the claim runs", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      File.write!(Path.join(dir, "meminfo"), meminfo(6))
      File.write!(Path.join(dir, "freed-meminfo"), meminfo(40))

      {out, 0} = entry(dir, bundle, "prepush")

      assert out =~ "lane-gate: seat 1 of demo runs tree", out
      assert filler_lines(dir) == ["systemctl --user stop lagrange-filler-warm-demo-1"], out
      refute File.exists?(Path.join(logs(dir), "filler.unit"))
      assert is_integer(waited(dir)), out
    end
  end

  describe "deployment/FR-1590/S3" do
    @describetag scenario: "deployment/FR-1590/S3"

    test "held seats leave the filler alone, and a calm filler thaws its frozen slice", %{
      tmp_dir: dir
    } do
      bundle = lane_bundle(dir)
      hold(dir, 1)
      hold(dir, 2)

      {out, 75} = entry(dir, bundle, "precommit")

      assert out =~ "all 2 lane-gate seats of demo are busy", out
      assert filler_lines(dir) == [], out
      assert waited(dir) == nil, out

      File.write!(Path.join(dir, "freezer"), "frozen\n")
      File.write!(Path.join(logs(dir), "filler.waited"), "#{System.os_time(:second) - 400}\n")

      {out, 0} =
        System.cmd(@filler, [],
          stderr_to_stdout: true,
          env: [{"LAGRANGE_FILLER_CONF", filler_conf(dir)} | env(dir)]
        )

      assert out =~
               ~r/lagrange-filler: thawed lagrange-filler\.slice; no lane-gate claim waited for 40\d s/,
             out

      assert "systemctl --user thaw lagrange-filler.slice" in log_lines(dir), out
    end
  end
end
