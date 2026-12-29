# protects: testing/FR-1571/S1 to S3, a lane gate run is admitted only while its measured cost and the costs of the runs
# already admitted fit the host's cores, and otherwise waits in the heavy queue naming its place, cost and cores in use;
# a gate with no history counts as its kind's median;
# testing/FR-1572/S1, a run at its wall with alone reruns pending or an overloaded host ends in overload with 75, not 124
defmodule LagrangeHost.LoopHostLaneGateCostAdmissionTest do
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

  @calm "5.00 5.00 5.00 3/900 1234\n"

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
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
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
  defp lock(dir, n), do: Path.join(logs(dir), "lane-gate-demo-#{n}.lock")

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
            {"LANE_GATE_COST_DIR", cost_dir(dir)},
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

  defp cost_dir(dir), do: Path.join(dir, "cost")

  defp history(dir, rows) do
    File.mkdir_p!(cost_dir(dir))
    File.write!(Path.join(cost_dir(dir), "runs"), Enum.map_join(rows, &"#{&1}\n"))
  end

  defp admitted(dir, runs) do
    File.mkdir_p!(Path.join(cost_dir(dir), "admitted"))

    for {name, gate, cost} <- runs do
      File.write!(
        Path.join([cost_dir(dir), "admitted", name]),
        "#{gate} #{cost} #{System.pid()}\n"
      )
    end
  end

  @median_ten [
    "prepush 100 10",
    "prepush 80 10",
    "prepush 120 10",
    "prepush 100 10",
    "prepush 90 10"
  ]

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_out, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.write!(Path.join(dir, "loadavg"), @calm)
    File.write!(Path.join(dir, "log"), "")
    timeless_settings(dir)
    File.mkdir_p!(Path.join(dir, "units"))
    %{tmp_dir: dir}
  end

  describe "testing/FR-1571/S1" do
    @describetag scenario: "testing/FR-1571/S1"

    test "a run that does not fit waits", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")
      history(dir, @median_ten)
      admitted(dir, [{"a", "prepush", 12}, {"b", "precommit", 14}])

      {out, 75} =
        entry(dir, bundle, [{"LANE_GATE_LOAD_WAIT_S", "3"}], [
          "prepush",
          "--grant=loop-train",
          "--wait"
        ])

      assert out =~
               "lagrange-lane-gate: place 1, cost 10, 26 of 32 cores in use; the run waits in the heavy queue",
             out

      assert out =~
               "lagrange-lane-gate: waited 3 s in the heavy queue on the cost; the host is busy",
             out

      refute out =~ "gate ran", out
      refute File.exists?(lock(dir, 1))
      assert dir |> cost_dir() |> Path.join("admitted") |> File.ls!() |> Enum.sort() == ["a", "b"]
    end
  end

  describe "testing/FR-1571/S2" do
    @describetag scenario: "testing/FR-1571/S2"

    test "a run that fits starts at a calm load", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")
      history(dir, @median_ten)
      admitted(dir, [{"a", "prepush", 12}])

      {out, 0} = entry(dir, bundle, [], ["prepush", "--grant=loop-train", "--wait"])

      assert out =~ "lane-gate: admitted at cost 10 with 22 of 32 cores in use", out
      assert out =~ "gate ran", out
      refute out =~ "the run waits in the heavy queue", out
      assert dir |> cost_dir() |> Path.join("admitted") |> File.ls!() == ["a"]
    end
  end

  describe "testing/FR-1571/S3" do
    @describetag scenario: "testing/FR-1571/S3"

    test "a run with no history counts as its kind's median, an outlier left out", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")
      history(dir, ["step:a 50 10", "step:b 60 10", "step:c 14578 100", "precommit 2000 10"])
      admitted(dir, [{"a", "precommit", 28}])

      {out, 75} =
        entry(dir, bundle, [{"LANE_GATE_LOAD_WAIT_S", "3"}], [
          "step:gatehouse.lanes",
          "--grant=loop-train",
          "--wait"
        ])

      assert out =~
               "lagrange-lane-gate: place 1, cost 5.5, 28 of 32 cores in use; the run waits in the heavy queue",
             out

      refute out =~ "gate ran", out
    end
  end

  describe "testing/FR-1572/S1" do
    @describetag scenario: "testing/FR-1572/S1"

    @pending "lane-gate: seat 1 of demo overload at its wall time of 2 s; " <>
               "alone reruns pending: test/a_test.exs:12, test/b_test.exs:30; "

    test "a wall during alone reruns is an overload", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)

      gate(dir, ~S"""
      printf 'test/a_test.exs:12\ntest/b_test.exs:30\n' > "$GATEHOUSE_PROGRESS_DIR/alone-core"
      echo 'alone reruns started'
      sleep 60
      """)

      {out, 75} =
        entry(dir, bundle, [{"LANE_GATE_MAX_S_HEAVY", "2"}], ["prepush", "--grant=loop-train"])

      assert out =~ "alone reruns started", out
      assert out =~ @pending, out
      refute out =~ "ran over its wall time", out
      refute File.exists?(lock(dir, 1))

      last = File.read!(Path.join(logs(dir), "lane-gate-demo-1.last.log"))
      assert last =~ @pending, last
    end

    test "a wall on a host over its load ceiling is an overload", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)

      gate(dir, ~S"""
      printf '40.00 40.00 40.00 3/900 1234\n' > "$STUB_LOADAVG"
      echo 'suite started'
      sleep 60
      """)

      {out, 75} =
        entry(dir, bundle, [{"LANE_GATE_MAX_S_HEAVY", "2"}], ["prepush", "--grant=loop-train"])

      assert out =~
               "overload at its wall time of 2 s; alone reruns pending: none; load 40.00 of the ceiling 32",
             out

      refute out =~ "ran over its wall time", out
    end

    test "a wall with nothing pending on a calm host is still exit 124", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'suite started'; sleep 60\n")

      {out, 124} =
        entry(dir, bundle, [{"LANE_GATE_MAX_S_HEAVY", "2"}], ["prepush", "--grant=loop-train"])

      assert out =~ "lane-gate: seat 1 of demo ran over its wall time of 2 s; stopped", out
      refute out =~ "overload", out
    end
  end
end
