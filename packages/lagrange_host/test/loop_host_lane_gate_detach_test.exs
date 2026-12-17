# protects: deployment/FR-482 and deployment/FR-483, `lagrange-lane-gate REPO GATE --detach` starts the run in a unit
# of its own and returns its id while the gate runs, a detached run is never stopped as hung up, and `attach ID` and
# `status ID` follow and read a detached run by its id
defmodule LagrangeHost.LoopHostLaneGateDetachTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stubs of loop_host_lane_gate_hangup_test.exs; `mix` runs STUB_GATE for a heavy run too, and systemd-run
  # without --wait starts its command in the background, detached from the caller, and returns at once.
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
    echo "mix $* in $(pwd) at $(git rev-parse HEAD 2>/dev/null) local_only=$GATEHOUSE_LOCAL_ONLY" >> "$STUB_LOG"
    if [ "$1" = precommit ] || [ "$1" = gatehouse.heavy ]; then
      [ -r "$STUB_GATE" ] && . "$STUB_GATE"
    fi
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-16}"
|,
    "systemd-run" => ~S|#!/bin/bash
max="" wait=""
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --slice=*) slice=${1#--slice=} ;;
    --property=RuntimeMaxSec=*) max=${1#--property=RuntimeMaxSec=} ;;
    --pipe) pipe=1 ;;
    --wait) wait=1 ;;
  esac
  shift
done
echo "systemd-run unit=$unit in $(pwd) slice=$slice pipe=$pipe wait=$wait RuntimeMaxSec=$max" >> "$STUB_LOG"
if [ -z "$wait" ]; then
  "$@" < /dev/null > /dev/null 2>&1 &
  exit 0
fi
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
    fi
    exit 0
    """
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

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
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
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
  defp lock(dir, n), do: Path.join(logs(dir), "lane-gate-demo-#{n}.lock")
  defp run_dir(dir, id), do: Path.join(logs(dir), "lane-gate-demo-runs/#{id}")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp stops(dir), do: Enum.filter(log_lines(dir), &(&1 =~ ~r/^systemctl --user stop /))

  defp env(dir, extra) do
    extra ++
      [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_UNITS", Path.join(dir, "units")},
        {"STUB_GATE", Path.join(dir, "gate.sh")},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
        {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "lane-gate-demo.env")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
  end

  defp settings(dir), do: Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")

  defp timeless_settings(dir) do
    kept =
      dir
      |> settings()
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(&(&1 =~ ~r/^LANE_GATE_(MAX_S_[A-Z]+|ORPHAN_S)=/))

    File.write!(Path.join(dir, "lane-gate-demo.env"), Enum.join(kept, "\n"))
  end

  # The entry with `stdin` (a file) on its standard input, as `ssh HOST lagrange-lane-gate demo ARGS < FILE` runs it.
  defp entry(dir, stdin, args, extra \\ []) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        stdin | args
      ],
      stderr_to_stdout: true,
      env: env(dir, extra)
    )
  end

  defp gate(dir, body), do: File.write!(Path.join(dir, "gate.sh"), body)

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
    %{bundle: bundle, base: base, tree: tree}
  end

  defp detach(dir, bundle, extra) do
    {out, status} = entry(dir, bundle, ["prepush", "--grant=loop-train", "--detach"], extra)
    assert status == 0, out
    [_, id] = Regex.run(~r/^lane-gate: run (\S+) of demo detached$/m, out) || flunk(out)
    {id, out}
  end

  # Polls every tenth of a second until `fun` returns a truthy value, at most `tenths` times.
  defp eventually(fun, tenths \\ 300) do
    case fun.() do
      value when value not in [nil, false] ->
        value

      _ when tenths > 0 ->
        Process.sleep(100)
        eventually(fun, tenths - 1)

      _ ->
        flunk("never happened")
    end
  end

  defp exit_of(dir, id) do
    case File.read(Path.join(run_dir(dir, id), "exit")) do
      {:ok, code} -> String.trim(code)
      _ -> nil
    end
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {out, 0} = converge(dir)
      %{first_converge: out}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.write!(Path.join(dir, "loadavg"), "0.50 0.40 0.30 1/100 1234\n")
    File.write!(Path.join(dir, "log"), "")
    timeless_settings(dir)
    File.mkdir_p!(Path.join(dir, "units"))
    %{tmp_dir: dir}
  end

  describe "deployment/FR-482/S1" do
    @describetag scenario: "deployment/FR-482/S1"

    test "a detach prints the seat line and the run id and returns while the gate runs", %{
      tmp_dir: dir
    } do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate first'; sleep 10; echo 'gate last'\n")

      {id, out} = detach(dir, bundle, [{"LANE_GATE_POLL_S", "1"}])
      assert out =~ "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert exit_of(dir, id) == nil

      assert eventually(fn -> exit_of(dir, id) end, 300) == "0"
      log = File.read!(Path.join(run_dir(dir, id), "run.log"))
      assert log =~ ~r/gate first\n(.*\n)*gate last\n/, log
      eventually(fn -> not File.exists?(lock(dir, 1)) end)
      refute File.exists?(Path.join(run_dir(dir, id), "bundle"))
    end
  end

  describe "deployment/FR-482/S2" do
    @describetag scenario: "deployment/FR-482/S2"

    test "a detached run whose client is gone runs to its end and frees its seat", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)
      gate(dir, "echo 'gate first'; sleep 4; exit 3\n")

      {id, _out} = detach(dir, bundle, [{"LANE_GATE_ORPHAN_S", "0"}, {"LANE_GATE_POLL_S", "1"}])

      assert eventually(fn -> exit_of(dir, id) end, 300) == "3"
      assert stops(dir) == [], Enum.join(log_lines(dir), "\n")
      eventually(fn -> not File.exists?(lock(dir, 1)) end)
    end
  end

  describe "deployment/FR-483/S1" do
    @describetag scenario: "deployment/FR-483/S1"

    test "an attach prints the state, the log from its start and the end state, and exits as the run",
         %{
           tmp_dir: dir
         } do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo first; sleep 4; echo last; exit 5\n")

      {id, _out} = detach(dir, bundle, [{"LANE_GATE_POLL_S", "1"}])
      Process.sleep(1000)
      {out, status} = entry(dir, "/dev/null", ["attach", id], [{"LANE_GATE_POLL_S", "1"}])

      assert status == 5, out
      line = "lane-gate: run #{id} of demo, gate prepush, tree #{tree}"

      assert out =~
               ~r/\A#{line}, running\n(.*\n)*first\n(.*\n)*last\n(?:lane-gate: seat \d+ of demo prepush exit 5: peak .*\n)?#{line}, exit 5\n\z/,
             out
    end
  end

  describe "deployment/FR-483/S2" do
    @describetag scenario: "deployment/FR-483/S2"

    test "status reads running, then the exit, and refuses an unknown id", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "sleep 3\n")

      {id, _out} = detach(dir, bundle, [{"LANE_GATE_POLL_S", "1"}])
      line = "lane-gate: run #{id} of demo, gate prepush, tree #{tree}"

      assert entry(dir, "/dev/null", ["status", id]) == {line <> ", running\n", 0}
      eventually(fn -> exit_of(dir, id) end, 300)
      assert entry(dir, "/dev/null", ["status", id]) == {line <> ", exit 0\n", 0}

      {out, 2} = entry(dir, "/dev/null", ["status", "20990101T000000Z-1"])
      assert out =~ "no run 20990101T000000Z-1 of demo", out
    end
  end
end
