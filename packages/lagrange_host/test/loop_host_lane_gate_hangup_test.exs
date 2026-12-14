# protects: deployment/FR-446 to deployment/FR-448, `lagrange-lane-gate REPO` streams its unit's run log to the
# client, ends a run whose last client hung up after the orphan time, frees a seat whose live holder lost its client or
# ran past its wall time by SIGTERM, joins a claim of a tree and gate already running to that run, stops a run at its
# wall time with exit 124, and the loop_host role writes the wall times and the orphan time into lane-gate-REPO.env;
# deployment/FR-1605 and deployment/FR-1606, each claim frees a stale holder with a seat free beside it, by the bound it
# recorded, and a holder whose run ended exits within the grace though its unit's end never reaches it
defmodule LagrangeHost.LoopHostLaneGateHangupTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stubs of loop_host_lane_gate_test.exs, with systemd-run and systemctl that behave like systemd where the
  # entry's new rules need it: systemd-run runs its command in a process group of its own in the background, records
  # its pid under STUB_UNITS/UNIT.pid, kills it at --property=RuntimeMaxSec= and waits for it; `systemctl --user stop
  # UNIT` kills that group. A precommit runs STUB_GATE when it exists. With STUB_UNITS/stuck, systemd-run ignores SIGTERM
  # and never returns once its command ended, recording its pid under STUB_UNITS/UNIT.runner, as a unit end that never
  # reaches the entry.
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
    if [ "$1" = precommit ]; then
      [ -r "$STUB_GATE" ] && . "$STUB_GATE"
      echo "precommit sees $(cat edit.txt 2>/dev/null || echo nothing)"
    fi
    if [ "$1" = gatehouse.heavy ]; then
      echo "heavy runs $*"
      exit "$(cat "$STUB_HEAVY_EXIT" 2>/dev/null || echo 0)"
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
    --slice=*) slice=${1#--slice=} ;;
    --property=RuntimeMaxSec=*) max=${1#--property=RuntimeMaxSec=} ;;
    --pipe) pipe=1 ;;
    --wait) wait=1 ;;
  esac
  shift
done
echo "systemd-run unit=$unit in $(pwd) slice=$slice pipe=$pipe wait=$wait RuntimeMaxSec=$max" >> "$STUB_LOG"
set -m
"$@" &
pid=$!
echo "$pid" > "$STUB_UNITS/$unit.pid"
echo "$$" > "$STUB_UNITS/$unit.runner"
[ -e "$STUB_UNITS/stuck" ] && trap '' TERM
timer=""
if [ -n "$max" ]; then
  (sleep "$max"; echo "systemd-run $unit over RuntimeMaxSec" >> "$STUB_LOG"; kill -TERM -"$pid") 2>/dev/null &
  timer=$!
fi
wait "$pid" 2>/dev/null
code=$?
[ -n "$timer" ] && kill -TERM -"$timer" 2>/dev/null
rm -f "$STUB_UNITS/$unit.pid"
if [ -e "$STUB_UNITS/stuck" ]; then
  echo "systemd-run $unit stuck after its command" >> "$STUB_LOG"
  while :; do sleep 1; done
fi
exit "$code"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    echo "systemctl $*" >> "$STUB_LOG"
    [ "$2" = list-units ] && { [ -e "$STUB_UNITS/${6%.service}.gone" ] || echo "$6 loaded"; exit 0; }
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
        "lagrange_loop_lane_gate_land_seats" => 0,
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => @owner
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  defp seat(dir, n),
    do: Path.join(home(dir), if(n == 1, do: "lane-gate/demo", else: "lane-gate/demo-#{n}"))

  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp lock(dir, n), do: Path.join(logs(dir), "lane-gate-demo-#{n}.lock")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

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
        {"STUB_HEAVY_EXIT", Path.join(dir, "heavy_exit")},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
        {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "lane-gate-demo.env")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
  end

  defp settings(dir), do: Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")

  # The role's settings without its wall times and orphan time, so each scenario sets its own through the environment.
  defp timeless_settings(dir) do
    kept =
      dir
      |> settings()
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(&(&1 =~ ~r/^LANE_GATE_(MAX_S_[A-Z]+|ORPHAN_S)=/))

    File.write!(Path.join(dir, "lane-gate-demo.env"), Enum.join(kept, "\n"))
  end

  # Runs the entry with `bundle` on its stdin, as `ssh HOST lagrange-lane-gate demo < bundle` does.
  defp entry(dir, bundle, extra \\ [], args \\ []) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle | args
      ],
      stderr_to_stdout: true,
      env: env(dir, extra)
    )
  end

  # The helpers a scenario's shell script sources, for clients it starts, kills and waits for:
  # `start NAME [GATE]` runs the entry behind a starter sh that does not exec it, with NAME.out, NAME.pid (the entry)
  # and NAME.code; `seated NAME` and `shows NAME TEXT` wait for a line; `hangup NAME` kills the starter with SIGKILL;
  # `gone NAME` waits for the entry to end and prints `NAME gone after N tenths`; `ended NAME` waits for NAME.code.
  @drive ~S"""
  start() {
    n="$1"; shift
    sh -c 'o="$1"; shift; "$0" demo "$@" < "$BUNDLE" > "$o.out" 2>&1 & echo $! > "$o.pid"; wait $!; echo $? > "$o.code"' \
      "$ENTRY" "$D/$n" "$@" &
    echo $! > "$D/$n.starter"
    i=0; until [ -s "$D/$n.pid" ]; do sleep 0.1; i=$((i + 1)); [ "$i" -lt 100 ] || { echo "$n never started"; return 1; }; done
  }
  shows() {
    i=0; until grep -q "$2" "$D/$1.out" 2>/dev/null; do
      sleep 0.1; i=$((i + 1)); [ "$i" -lt 600 ] || { echo "$1 never showed $2"; cat "$D/$1.out"; return 1; }
    done
  }
  seated() { shows "$1" '^lane-gate: seat '; }
  hangup() { kill -9 "$(cat "$D/$1.starter")"; wait "$(cat "$D/$1.starter")" 2>/dev/null; return 0; }
  gone() {
    i=0; while kill -0 "$(cat "$D/$1.pid")" 2>/dev/null; do
      sleep 0.1; i=$((i + 1)); [ "$i" -lt 900 ] || break
    done
    echo "$1 gone after $i tenths"
  }
  ended() {
    i=0; until [ -s "$D/$1.code" ]; do sleep 0.1; i=$((i + 1)); [ "$i" -lt 900 ] || { echo "$1 never ended"; return 1; }; done
    echo "$1 exited $(cat "$D/$1.code")"
  }
  hold() {
    n="$1"; L="$LOGS/lane-gate-demo-$n.lock"; mkdir -p "$L/clients"
    ( sh "$D/holder.sh" "$D/h$n.trap" "$L" "${KEEP:-}" & echo $! > "$D/h$n.pid" )
    cat "$D/h$n.pid" > "$L/pid"
    echo "$2" > "$L/key"
    echo "tree ${2%% *} from elsewhere" > "$L/holder"
    date +%s > "$L/started"
    [ -n "${BARE:-}" ] || echo "$$" > "$L/client"
  }
  ago() { echo $(($(date +%s) - $3)) > "$LOGS/lane-gate-demo-$1.lock/$2"; }
  release() { for n in "$@"; do kill -9 "$(cat "$D/h$n.pid")" 2>/dev/null; done; return 0; }
  """

  # A seat's holder for `hold N KEY`: a live sh, reparented to pid 1, that writes `term` to its trap file on SIGTERM
  # and, unless KEEP is set, removes its lock and exits, as the entry's own end does.
  @holder ~S"""
  trap 'echo term >> "$1"; [ -n "$3" ] || { rm -rf "$2"; exit 0; }' TERM
  while :; do sleep 0.2; done
  """

  # Runs `script` in bash with the helpers above, BUNDLE and ENTRY, from `dir`.
  defp drive(dir, bundle, script, extra) do
    File.write!(Path.join(dir, "drive.sh"), @drive)
    File.write!(Path.join(dir, "holder.sh"), @holder)

    System.cmd("bash", ["-c", ". \"$D/drive.sh\"\n" <> script],
      stderr_to_stdout: true,
      cd: dir,
      env:
        env(dir, extra) ++
          [
            {"D", dir},
            {"LOGS", logs(dir)},
            {"BUNDLE", bundle},
            {"ENTRY", Path.join(dir, "bin/lagrange-lane-gate")}
          ]
    )
  end

  defp gate(dir, body), do: File.write!(Path.join(dir, "gate.sh"), body)

  # A lane cloned from the mirror with `edit.txt` written and not committed, bundled as
  # BASE..TREE the way the workstation sends it: BASE `base`, TREE a commit of the work tree.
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
    %{bundle: bundle, base: base, tree: tree, commit: commit}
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

  describe "deployment/FR-446/S1" do
    @describetag scenario: "deployment/FR-446/S1"

    test "the unit writes the run log and the entry streams it to the client and exits with the gate's status",
         %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo one; sleep 1; echo two; sleep 1; echo three; exit 4\n")

      {out, 4} = entry(dir, bundle, [{"LANE_GATE_POLL_S", "1"}])

      assert out =~ "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert out =~ ~r/one\ntwo\nthree\n/, out
      refute File.exists?(lock(dir, 1))
    end

    @hangup [{"LANE_GATE_ORPHAN_S", "0"}, {"LANE_GATE_POLL_S", "1"}]
    @last_line "lane-gate: seat 1 of demo stopped, its client is gone"

    defp tenths(out, name) do
      [_, n] = Regex.run(~r/#{name} gone after (\d+) tenths/, out)
      String.to_integer(n)
    end

    defp stopped_and_freed(dir, base, out) do
      assert Enum.any?(
               log_lines(dir),
               &(&1 == "systemctl --user stop lagrange-lane-gate-demo-1")
             ),
             out

      refute File.exists?(lock(dir, 1)), out
      assert git(~w(rev-parse HEAD), cd: seat(dir, 1)) == base
      refute File.exists?(Path.join(seat(dir, 1), "edit.txt"))

      last = File.read!(Path.join(logs(dir), "lane-gate-demo-1.last.log"))
      assert last =~ "gate started", last
      assert last |> String.trim_trailing() |> String.ends_with?(@last_line), last
    end

    test "the client killed after the first line stops the unit and frees the seat within 3 s",
         %{tmp_dir: dir} do
      %{bundle: bundle, base: base, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate started'; sleep 60\n")

      {out, 0} =
        drive(dir, bundle, "start a; shows a 'gate started'; hangup a; gone a", @hangup)

      assert tenths(out, "a") <= 30, out
      stopped_and_freed(dir, base, out)

      gate(dir, "true\n")
      {next, 0} = entry(dir, bundle)
      assert next =~ "lane-gate: seat 1 of demo runs tree #{tree}", next
    end

    test "a killed sshd-session whose shell lives on is a gone client, and the entry exits 129",
         %{tmp_dir: dir} do
      %{bundle: bundle, base: base} = lane_bundle(dir)
      gate(dir, "echo 'gate started'; sleep 60\n")

      # The session process starts a shell that does not exec the entry, as an account's shell may; the fake session
      # is a link named sshd-session, since macOS kills a copy of a system binary.
      script = ~S"""
      mkdir -p "$D/fake"
      ln -s "$(command -v sh)" "$D/fake/sshd-session"
      printf '%s\n' '"$ENTRY" demo < "$BUNDLE" > "$D/b.out" 2>&1 & echo $! > "$D/b.pid"; wait $!; echo $? > "$D/b.code"' > "$D/inner.sh"
      "$D/fake/sshd-session" -c 'sh "$0"; :' "$D/inner.sh" &
      fake=$!
      shows b 'gate started'
      kill -9 "$fake"; wait "$fake" 2>/dev/null
      gone b
      ended b
      """

      {out, 0} = drive(dir, bundle, script, @hangup)

      assert tenths(out, "b") <= 30, out
      assert out =~ "b exited 129", out
      stopped_and_freed(dir, base, out)
    end
  end

  describe "deployment/FR-446/S2" do
    @describetag scenario: "deployment/FR-446/S2"

    @orphan [{"LANE_GATE_ORPHAN_S", "10"}, {"LANE_GATE_POLL_S", "1"}]

    test "a rerun of the tree 2 s after the hangup attaches, and the run is not stopped", %{
      tmp_dir: dir
    } do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate first'; sleep 14; echo 'gate last'; exit 5\n")

      script = ~S"""
      start a; shows a 'gate first'
      hangup a
      sleep 2
      start b; shows b ', attached$'
      ended b; gone a
      """

      {out, 0} = drive(dir, bundle, script, @orphan)

      assert out =~ "b exited 5", out
      attached = read(dir, "b.out")

      assert attached =~
               "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as lagrange-lane-gate-demo-1, attached\n",
             attached

      assert attached =~ ~r/gate first\n(.*\n)*gate last\n/, attached
      assert stops(dir) == [], Enum.join(log_lines(dir), "\n")
      assert [_] = units_started(dir)
      refute File.exists?(lock(dir, 1))
    end

    test "with no new client the run is stopped after the orphan time", %{tmp_dir: dir} do
      %{bundle: bundle, base: base} = lane_bundle(dir)
      gate(dir, "echo 'gate started'; sleep 60\n")

      {out, 0} =
        drive(dir, bundle, "start a; shows a 'gate started'; hangup a; gone a", @orphan)

      assert tenths(out, "a") in 95..140, out
      stopped_and_freed(dir, base, out)
    end
  end

  # Seat 1 was taken by the bundle once its stale holder had SIGTERM; seat 2's holder got no signal.
  defp freed_seat_one(dir, tree, out) do
    assert out =~ "b exited 0", out
    claimed = read(dir, "b.out")

    assert claimed =~ "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice",
           claimed

    assert claimed =~ "gate ran", claimed
    assert read(dir, "h1.trap") == "term\n"
    refute File.exists?(Path.join(dir, "h2.trap"))
  end

  describe "deployment/FR-446/S3" do
    @describetag scenario: "deployment/FR-446/S3"

    @stale [{"LANE_GATE_ORPHAN_S", "10"}, {"LANE_GATE_POLL_S", "1"}]

    test "a live holder without a client for longer than the orphan time gets SIGTERM and its seat is taken",
         %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      script = ~S"""
      hold 1 "uuuu precommit"; ago 1 orphaned 100
      hold 2 "vvvv precommit"
      start b; ended b
      release 1 2
      """

      {out, 0} = drive(dir, bundle, script, @stale)
      freed_seat_one(dir, tree, out)
    end

    test "a live holder with no client file and parent pid 1 gets SIGTERM", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      script = ~S"""
      BARE=1 hold 1 "uuuu precommit"
      hold 2 "vvvv precommit"
      start b; ended b
      release 1 2
      """

      {out, 0} = drive(dir, bundle, script, @stale)
      freed_seat_one(dir, tree, out)
    end

    test "a holder that keeps its lock past the grace is killed and its lock removed", %{
      tmp_dir: dir
    } do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      script = ~S"""
      KEEP=1 hold 1 "uuuu precommit"; ago 1 orphaned 100
      hold 2 "vvvv precommit"
      start b; ended b
      if kill -0 "$(cat "$D/h1.pid")" 2>/dev/null; then echo "h1 alive"; else echo "h1 dead"; fi
      release 1 2
      """

      {out, 0} = drive(dir, bundle, script, [{"LANE_GATE_GRACE_S", "1"} | @stale])
      freed_seat_one(dir, tree, out)
      assert out =~ "h1 dead", out

      assert Enum.any?(
               log_lines(dir),
               &(&1 == "systemctl --user stop lagrange-lane-gate-demo-1")
             ),
             Enum.join(log_lines(dir), "\n")
    end
  end

  describe "deployment/FR-448/S3" do
    @describetag scenario: "deployment/FR-448/S3"

    test "a live holder started longer ago than its wall time and the grace gets SIGTERM", %{
      tmp_dir: dir
    } do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      script = ~S"""
      hold 1 "uuuu prepush"; ago 1 started 1000
      hold 2 "vvvv precommit"
      start b; ended b
      release 1 2
      """

      {out, 0} =
        drive(dir, bundle, script, [
          {"LANE_GATE_MAX_S_HEAVY", "100"},
          {"LANE_GATE_GRACE_S", "300"},
          {"LANE_GATE_POLL_S", "1"}
        ])

      freed_seat_one(dir, tree, out)
    end
  end

  describe "deployment/FR-1605/S1" do
    @describetag scenario: "deployment/FR-1605/S1"

    test "a precommit step's holder past its wall time and the grace is freed while another seat is free",
         %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      script = ~S"""
      hold 1 "uuuu precommit-step:affected"; ago 1 started 1000
      start b; ended b
      release 1
      """

      {out, 0} =
        drive(dir, bundle, script, [
          {"LANE_GATE_MAX_S_PRECOMMIT", "100"},
          {"LANE_GATE_GRACE_S", "300"},
          {"LANE_GATE_POLL_S", "1"}
        ])

      freed_seat_one(dir, tree, out)
    end
  end

  describe "deployment/FR-1605/S2" do
    @describetag scenario: "deployment/FR-1605/S2"

    test "a holder whose recorded session is gone is marked by a claim and freed by a claim after the orphan time",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      script = ~S"""
      hold 1 "uuuu precommit"
      sh -c 'exit 0' & dead=$!; wait "$dead"
      echo "$dead" > "$LOGS/lane-gate-demo-1.lock/client"
      start b; ended b
      if [ -s "$LOGS/lane-gate-demo-1.lock/orphaned" ]; then echo "seat 1 marked"; fi
      sleep 2
      start c; ended c
      release 1
      """

      {out, 0} =
        drive(dir, bundle, script, [{"LANE_GATE_ORPHAN_S", "1"}, {"LANE_GATE_POLL_S", "1"}])

      assert out =~ "b exited 0", out
      assert out =~ "seat 1 marked", out
      assert read(dir, "b.out") =~ "lane-gate: seat 2 of demo runs tree", read(dir, "b.out")
      assert out =~ "c exited 0", out
      assert read(dir, "c.out") =~ "lane-gate: seat 1 of demo runs tree", read(dir, "c.out")
      assert read(dir, "h1.trap") == "term\n"
    end
  end

  describe "deployment/FR-1605/S3" do
    @describetag scenario: "deployment/FR-1605/S3"

    test "a holder is judged by the bound it recorded, so a run waiting in the heavy queue keeps its seat",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")

      script = ~S"""
      hold 1 "uuuu step:affected"; ago 1 started 1000
      echo 5000 > "$LOGS/lane-gate-demo-1.lock/bound"
      hold 2 "vvvv precommit"
      start b; ended b
      release 1 2
      """

      {out, 0} =
        drive(dir, bundle, script, [
          {"LANE_GATE_MAX_S_HEAVY", "100"},
          {"LANE_GATE_GRACE_S", "300"},
          {"LANE_GATE_POLL_S", "1"}
        ])

      assert out =~ "b exited 75", out
      assert read(dir, "b.out") =~ "all 2 lane-gate seats of demo are busy", read(dir, "b.out")
      refute File.exists?(Path.join(dir, "h1.trap"))
    end
  end

  # The stuck systemd-run of seat 1: whether it still lives, then it is killed either way.
  @runner ~S"""
  R="$(cat "$D/units/lagrange-lane-gate-demo-1.runner")"
  if kill -0 "$R" 2>/dev/null; then echo "runner alive"; else echo "runner gone"; fi
  kill -9 "$R" "$(cat "$D/a.pid")" 2>/dev/null
  true
  """

  describe "deployment/FR-1606/S1" do
    @describetag scenario: "deployment/FR-1606/S1"

    test "a holder whose run wrote its exit ends with it within the grace though systemd-run never returns",
         %{tmp_dir: dir} do
      %{bundle: bundle, base: base} = lane_bundle(dir)
      gate(dir, "echo 'gate ran'; exit 3\n")

      script = "touch \"$D/units/stuck\"; start a; seated a; ended a\n" <> @runner

      {out, 0} =
        drive(dir, bundle, script, [{"LANE_GATE_GRACE_S", "1"}, {"LANE_GATE_POLL_S", "1"}])

      assert out =~ "a exited 3", out
      assert out =~ "runner gone", out
      refute File.exists?(lock(dir, 1))
      assert git(~w(rev-parse HEAD), cd: seat(dir, 1)) == base

      last = File.read!(Path.join(logs(dir), "lane-gate-demo-1.last.log"))
      assert last =~ "gate ran", last

      assert last
             |> String.trim_trailing()
             |> String.ends_with?("lane-gate: seat 1 of demo ended after its run exited 3"),
             last
    end
  end

  describe "deployment/FR-1606/S2" do
    @describetag scenario: "deployment/FR-1606/S2"

    test "a holder over its wall time ends with 124 though systemd-run ignores SIGTERM", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)
      gate(dir, "echo 'gate started'; sleep 60\n")

      script = "touch \"$D/units/stuck\"; start a; seated a; ended a\n" <> @runner

      {out, 0} =
        drive(dir, bundle, script, [
          {"LANE_GATE_MAX_S_PRECOMMIT", "2"},
          {"LANE_GATE_GRACE_S", "1"},
          {"LANE_GATE_POLL_S", "1"}
        ])

      assert out =~ "a exited 124", out
      assert out =~ "runner gone", out
      refute File.exists?(lock(dir, 1))

      last = File.read!(Path.join(logs(dir), "lane-gate-demo-1.last.log"))

      assert last
             |> String.trim_trailing()
             |> String.ends_with?(
               "lane-gate: seat 1 of demo ran over its wall time of 2 s; stopped"
             ),
             last
    end
  end

  describe "deployment/FR-448/S1" do
    @describetag scenario: "deployment/FR-448/S1"

    @wall_line "lane-gate: seat 1 of demo ran over its wall time of 2 s; stopped"

    test "a precommit over its wall time of 2 s is stopped within 4 s, exits 124 and its unit has the grace on top",
         %{tmp_dir: dir} do
      %{bundle: bundle, base: base} = lane_bundle(dir)
      gate(dir, "echo 'gate started'; sleep 60\n")

      {out, 0} =
        drive(dir, bundle, "start a; seated a; gone a; ended a", [
          {"LANE_GATE_MAX_S_PRECOMMIT", "2"},
          {"LANE_GATE_POLL_S", "1"}
        ])

      assert tenths(out, "a") <= 40, out
      assert out =~ "a exited 124", out
      client = read(dir, "a.out")
      assert client =~ @wall_line <> "\n", client

      assert [unit] = units_started(dir)
      assert unit =~ ~r/ RuntimeMaxSec=302$/, unit
      assert stops(dir) != [], Enum.join(log_lines(dir), "\n")
      refute File.exists?(lock(dir, 1))
      assert git(~w(rev-parse HEAD), cd: seat(dir, 1)) == base

      last = File.read!(Path.join(logs(dir), "lane-gate-demo-1.last.log"))
      assert last |> String.trim_trailing() |> String.ends_with?(@wall_line), last
    end

    test "a prepush takes the heavy wall time, and a wall time of 0 sets no limit", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)
      gate(dir, "true\n")

      times = [
        {"LANE_GATE_MAX_S_PRECOMMIT", "1"},
        {"LANE_GATE_MAX_S_HEAVY", "50"},
        {"LANE_GATE_GRACE_S", "10"}
      ]

      {_, 0} = entry(dir, bundle, times, ["prepush", "--grant=loop-train"])
      {_, 0} = entry(dir, bundle, [{"LANE_GATE_MAX_S_PRECOMMIT", "0"}])

      assert [heavy, precommit] = units_started(dir)
      assert heavy =~ ~r/ RuntimeMaxSec=60$/, heavy
      assert precommit =~ ~r/ RuntimeMaxSec=$/, precommit
    end
  end

  describe "deployment/FR-448/S2" do
    @describetag scenario: "deployment/FR-448/S2"

    test "the role writes both wall times and the orphan time from its defaults, and a second converge changes nothing",
         %{tmp_dir: dir, first_converge: first} do
      body = File.read!(settings(dir))
      assert body =~ "LANE_GATE_MAX_S_PRECOMMIT=3600\n", first <> body
      assert body =~ "LANE_GATE_MAX_S_HEAVY=14400\n", body
      assert body =~ "LANE_GATE_ORPHAN_S=300\n", body

      {again, 0} = converge(dir)
      assert again =~ "changed=0", again
    end
  end

  defp units_started(dir), do: Enum.filter(log_lines(dir), &(&1 =~ ~r/^systemd-run unit=/))

  defp stops(dir),
    do:
      Enum.filter(log_lines(dir), &(&1 =~ ~r/^systemctl --user stop lagrange-lane-gate-demo-1$/))

  defp read(dir, name), do: File.read!(Path.join(dir, name))

  describe "deployment/FR-447/S1" do
    @describetag scenario: "deployment/FR-447/S1"

    test "the same tree with every seat held attaches to its run, prints it from the start and exits as it exits",
         %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate first'; sleep 6; echo 'gate last'; exit 6\n")

      # Seat 2 is held by tree U, with a live holder.
      script = ~S"""
      start a; shows a 'gate first'
      sleep 120 & holder=$!
      mkdir -p "$LOGS/lane-gate-demo-2.lock/clients"
      echo "$holder" > "$LOGS/lane-gate-demo-2.lock/pid"
      echo "$$" > "$LOGS/lane-gate-demo-2.lock/client"
      echo "uuuu precommit" > "$LOGS/lane-gate-demo-2.lock/key"
      echo "tree uuuu from lane-two" > "$LOGS/lane-gate-demo-2.lock/holder"
      start b; ended b; ended a
      kill "$holder"
      """

      {out, 0} = drive(dir, bundle, script, [{"LANE_GATE_POLL_S", "1"}])

      assert out =~ "a exited 6", out
      assert out =~ "b exited 6", out
      attached = read(dir, "b.out")

      assert attached =~
               "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as lagrange-lane-gate-demo-1, attached\n",
             attached

      assert attached =~ ~r/gate first\n(.*\n)*gate last\n/, attached
      assert [_] = units_started(dir), Enum.join(log_lines(dir), "\n")
      refute File.exists?(lock(dir, 3))
    end
  end

  describe "deployment/FR-447/S2" do
    @describetag scenario: "deployment/FR-447/S2"

    test "the first client goes, the attached one keeps the run and exits with its status",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      gate(dir, "echo 'gate first'; sleep 10; exit 3\n")

      script = ~S"""
      start a; shows a 'gate first'
      start b; shows b ', attached$'
      hangup a
      ended b; gone a
      """

      {out, 0} = drive(dir, bundle, script, @hangup)

      assert out =~ "b exited 3", out
      assert stops(dir) == [], Enum.join(log_lines(dir), "\n")
      assert [_] = units_started(dir)
      refute File.exists?(lock(dir, 1))
    end
  end

  describe "deployment/FR-447/S3" do
    @describetag scenario: "deployment/FR-447/S3"

    test "the same tree for another gate takes the free seat and starts its own unit",
         %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      gate(dir, "echo 'gate first'; sleep 6\n")

      {out, 0} =
        drive(
          dir,
          bundle,
          "start a; shows a 'gate first'; start b prepush --grant=loop-train; ended b; ended a",
          [
            {"LANE_GATE_POLL_S", "1"}
          ]
        )

      assert out =~ "b exited 0", out
      prepush = read(dir, "b.out")

      assert prepush =~
               "lane-gate: seat 2 of demo runs tree #{tree} in lagrange-runs.slice as lagrange-lane-gate-demo-2\n",
             prepush

      refute prepush =~ "attached", prepush
      assert prepush =~ "heavy runs gatehouse.heavy -- mix prepush", prepush

      assert [one, two] = units_started(dir)
      assert one =~ "unit=lagrange-lane-gate-demo-1 "
      assert two =~ "unit=lagrange-lane-gate-demo-2 "
    end
  end

  describe "REPO cancel" do
    @describetag scenario: "deployment/FR-1517/S1"

    test "ends the waiting client with a cancelled line and exit 130, and says what it stopped",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      gate(dir, "echo 'gate started'; sleep 60\n")

      script =
        "start a; shows a 'gate started'; \"$ENTRY\" demo cancel; echo cancel exit $?; ended a"

      {out, 0} = drive(dir, bundle, script, @hangup)

      assert out =~ "lane-gate: stopped lagrange-lane-gate-demo-1", out
      assert out =~ "cancel exit 0", out
      assert out =~ "a exited 130", out
      assert File.read!(Path.join(dir, "a.out")) =~ "lane-gate: cancelled"
      refute File.exists?(Path.join(logs(dir), "lane-gate-demo-1.lock"))
    end

    @tag scenario: "deployment/FR-1517/S2"
    test "with nothing running says so and exits 0", %{tmp_dir: dir} do
      {out, 0} = drive(dir, "unused", "\"$ENTRY\" demo cancel", [])
      assert out =~ "lane-gate: nothing to cancel"
    end
  end
end
