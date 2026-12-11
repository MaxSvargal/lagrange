# protects: deployment/FR-560/S1 to S4, an attached heavy claim with `--wait` takes a seat over the load ceiling and
# waits in the heavy queue, its wall time counted from the queue's admission and its wait bounded by
# LANE_GATE_LOAD_WAIT_S, while the seat rules and an attached claim without `--wait` still exit 75
defmodule LagrangeHost.LoopHostLaneGateLoadWaitTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stubs of loop_host_lane_gate_hangup_test.exs. `mix gatehouse.heavy` is a fake queue: it prints `heavy run
  # H1: queued`, holds the run while the five-minute load of STUB_LOADAVG is at or over STUB_CEILING, then prints
  # `heavy run H1: running`, runs STUB_GATE and exits with its status.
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
    if [ "$1" = gatehouse.heavy ] && [ "$2" = -- ]; then
      echo "heavy run H1: queued" >&2
      while awk -v c="$STUB_CEILING" '{ exit !($2 >= c) }' "$STUB_LOADAVG"; do sleep 0.2; done
      echo "heavy run H1: running" >&2
      . "$STUB_GATE"
    fi
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-16}"
|,
    "systemd-run" => ~S|#!/bin/bash
max=""
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --property=RuntimeMaxSec=*) max=${1#--property=RuntimeMaxSec=} ;;
  esac
  shift
done
echo "systemd-run unit=$unit RuntimeMaxSec=$max" >> "$STUB_LOG"
set -m
"$@" &
pid=$!
echo "$pid" > "$STUB_UNITS/$unit.pid"
wait "$pid" 2>/dev/null
code=$?
rm -f "$STUB_UNITS/$unit.pid"
exit "$code"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    echo "systemctl $*" >> "$STUB_LOG"
    if [ "$1" = --user ] && [ "$2" = stop ] && [ -r "$STUB_UNITS/$3.pid" ]; then
      pid=$(cat "$STUB_UNITS/$3.pid")
      kill -TERM -"$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
      i=0
      while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
    fi
    exit 0
    """
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  @over "41.77 41.77 40.00 3/900 1234\n"
  @under "20.00 20.00 30.00 3/900 1234\n"
  @waits "lagrange-lane-gate: load 41.77 at or over the ceiling 32 of 32 cores; the run waits in the heavy queue"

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
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_load_per_cpu" => 1,
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => @owner
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp lock(dir, n), do: Path.join(logs(dir), "lane-gate-demo-#{n}.lock")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp units_started(dir),
    do: Enum.filter(log_lines(dir), &String.starts_with?(&1, "systemd-run "))

  # The role's settings without its wall times and orphan time, so each scenario sets its own.
  defp timeless_settings(dir) do
    kept =
      Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(&(&1 =~ ~r/^LANE_GATE_(MAX_S_[A-Z]+|ORPHAN_S)=/))

    File.write!(Path.join(dir, "lane-gate-demo.env"), Enum.join(kept, "\n"))
  end

  defp entry(dir, bundle, extra, args) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle | args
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
            {"STUB_UNITS", Path.join(dir, "units")},
            {"STUB_GATE", Path.join(dir, "gate.sh")},
            {"STUB_LOADAVG", Path.join(dir, "loadavg")},
            {"STUB_CEILING", "32"},
            {"STUB_CORES", "32"},
            {"LANE_GATE_LOAD_PER_CPU", "1"},
            {"LANE_GATE_POLL_S", "1"},
            {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
            {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "lane-gate-demo.env")},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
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

  defp gate(dir, body), do: File.write!(Path.join(dir, "gate.sh"), body)

  # Waits until the run log of seat 1 holds `text`, at most `ms`.
  defp await_run_log(dir, text, ms) do
    log = Path.join(lock(dir, 1), "run.log")

    Enum.reduce_while(1..div(ms, 100), nil, fn _, _ ->
      if File.read(log) |> elem(1) |> to_string() =~ text do
        {:halt, :ok}
      else
        Process.sleep(100)
        {:cont, :timeout}
      end
    end)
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
    File.write!(Path.join(dir, "loadavg"), @over)
    File.write!(Path.join(dir, "log"), "")
    timeless_settings(dir)
    File.mkdir_p!(Path.join(dir, "units"))
    %{tmp_dir: dir}
  end

  describe "deployment/FR-560/S1" do
    @describetag scenario: "deployment/FR-560/S1"

    test "an attached prepush over the ceiling waits in the heavy queue, runs once the load falls and its wall time counts from admission",
         %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'; sleep 2; exit 3\n")

      # A wall time of 6 s, shorter than the 8 s the run waits in the queue and longer than the 2 s gate and a poll.
      run =
        Task.async(fn ->
          entry(dir, bundle, [{"LANE_GATE_MAX_S_HEAVY", "6"}], [
            "prepush",
            "--grant=loop-train",
            "--wait"
          ])
        end)

      assert await_run_log(dir, "heavy run H1: queued", 120_000) == :ok
      Process.sleep(8_000)
      File.write!(Path.join(dir, "loadavg"), @under)

      {out, code} = Task.await(run, 240_000)

      assert code == 3, out
      [_, after_wait] = String.split(out, @waits <> "\n", parts: 2)
      assert after_wait =~ ~r/heavy run H1: queued\n.*heavy run H1: running\n.*gate ran/s, out
      refute File.exists?(lock(dir, 1))
    end
  end

  describe "deployment/FR-560/S2" do
    @describetag scenario: "deployment/FR-560/S2"

    test "a run still queued after LANE_GATE_LOAD_WAIT_S ends 75 and frees its seat", %{
      tmp_dir: dir
    } do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      started = System.monotonic_time(:millisecond)

      {out, 75} =
        entry(dir, bundle, [{"LANE_GATE_LOAD_WAIT_S", "5"}], [
          "prepush",
          "--grant=loop-train",
          "--wait"
        ])

      took = System.monotonic_time(:millisecond) - started

      assert out =~ @waits, out

      assert out =~
               "lagrange-lane-gate: waited 5 s in the heavy queue on the load; the host is busy",
             out

      refute out =~ "gate ran", out
      refute File.exists?(lock(dir, 1))
      # The entry boots, fetches and checks out first; the wait itself is 5 s plus one poll.
      assert took >= 5_000, "ended after #{took} ms"
    end
  end

  describe "deployment/FR-560/S3" do
    @describetag scenario: "deployment/FR-560/S3"

    test "a heavy holder of one seat of two still refuses with exit 75 and no seat is taken", %{
      tmp_dir: dir
    } do
      bundle = lane_bundle(dir)
      File.mkdir_p!(lock(dir, 1))
      File.write!(Path.join(lock(dir, 1), "pid"), System.pid() <> "\n")
      File.write!(Path.join(lock(dir, 1), "gate"), "prepush\n")
      File.write!(Path.join(lock(dir, 1), "holder"), "tree aaaa from lane-one\n")

      {out, 75} = entry(dir, bundle, [], ["prepush", "--grant=loop-train", "--wait"])

      assert out =~
               "lagrange-lane-gate: heavy gates hold 1 of 2 lane-gate seats of demo, one stays for light runs: seat 1: prepush tree aaaa from lane-one",
             out

      refute File.exists?(lock(dir, 2))
      assert units_started(dir) == []
    end
  end

  describe "deployment/FR-560/S4" do
    @describetag scenario: "deployment/FR-560/S4"

    test "an attached prepush without --wait keeps the refusal at the door", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      {out, 75} = entry(dir, bundle, [], ["prepush", "--grant=loop-train"])

      assert out =~
               "lagrange-lane-gate: load 41.77 at or over the ceiling 32 of 32 effective cores (32 vCPUs, 0% stolen); the host is busy",
             out

      refute File.exists?(lock(dir, 1))
      assert units_started(dir) == []
    end
  end
end
