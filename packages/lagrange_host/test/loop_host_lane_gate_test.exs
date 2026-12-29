# protects: deployment/FR-370/S1 to S4, the loop_host role installs the lane-gate entry and a clone per seat once,
# and `lagrange-lane-gate REPO` runs a bundled tree's commit gate in lagrange-runs.slice, streams it, returns its
# status and restores the clone, refuses with 75 when the seats are held or the host has fewer idle cores than its
# floor, and refuses a bundle over a commit the mirror does not hold, starting nothing; deployment/FR-422/S1, a prepush
# or a step from a bundle runs inside the host heavy queue under the load ceiling, and the heavy verbs reach its queue;
# deployment/FR-527/S1 and S2, heavy gates leave one lane-gate seat to light runs, which may hold every seat;
# testing/FR-1476/S1 and S2, a precommit-step runs light outside the heavy queue and a step inside it;
# deployment/FR-2027/S1 to S3, a light gate of class land starts on LANE_GATE_LAND_FLOOR, at most LANE_GATE_FLOOR,
# while other light gates keep LANE_GATE_FLOOR and a heavy gate of class land keeps its ceiling;
# a landing check (`--class land`) never waits behind lane runs: it takes the LANE_GATE_LAND_SEATS seats a lane claim
# leaves free, runs below its idle floor while a lane run holds a seat, waits for the next free seat while lane claims
# yield to it, and marks its heavy run GATEHOUSE_HEAVY_CLASS=land for the heavy queue;
# testing/FR-1835/S1 and S2, --keep-going reaches the run and a step's --files run it on those paths only;
# deployment/FR-9171/S1, a claim takes the free seat whose deps were fetched for the bundle's mix.lock first;
# deployment/FR-9173/S1, a run's VMs get the host's cores over the weight of its gate
defmodule LagrangeHost.LoopHostLaneGateTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import Bitwise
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
    echo "mix $* in $(pwd) at $(git rev-parse HEAD 2>/dev/null) local_only=$GATEHOUSE_LOCAL_ONLY" >> "$STUB_LOG"
    echo "budget ${GATEHOUSE_BUDGET_CORES:-none} over ${GATEHOUSE_RUN_WEIGHT:-none}"
    [ -z "$GATEHOUSE_KEEP_GOING" ] || echo "keep going $GATEHOUSE_KEEP_GOING"
    if [ "$1" = precommit ]; then
      echo "precommit sees $(cat edit.txt 2>/dev/null || echo nothing)"
      [ -e "$STUB_MIX_FAIL" ] && { echo "** (Mix) precommit failed"; exit 3; }
    fi
    if [ "$1" = gatehouse.heavy ]; then
      echo "heavy runs $*"
      echo "heavy class ${GATEHOUSE_HEAVY_CLASS:-none}"
      exit "$(cat "$STUB_HEAVY_EXIT" 2>/dev/null || echo 0)"
    fi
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
    --slice=*) slice=${1#--slice=} ;;
    --pipe) pipe=1 ;;
    --wait) wait=1 ;;
  esac
  shift
done
echo "systemd-run unit=$unit in $(pwd) slice=$slice pipe=$pipe wait=$wait" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
[ "$2" = list-units ] && echo "$6 loaded"
exit 0
|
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
  defp settings(dir), do: Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")

  defp seat(dir, n),
    do: Path.join(home(dir), if(n == 1, do: "lane-gate/demo", else: "lane-gate/demo-#{n}"))

  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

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
      env:
        extra ++
          [
            {"HOME", home(dir)},
            {"GIT_CONFIG_GLOBAL", "/dev/null"},
            {"GIT_CONFIG_SYSTEM", "/dev/null"},
            {"STUB_HOMES", Path.join(dir, "homes")},
            {"STUB_LOG", Path.join(dir, "log")},
            {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
            {"STUB_HEAVY_EXIT", Path.join(dir, "heavy_exit")},
            {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
    )
  end

  # A lane cloned from the mirror with `edit.txt` written and not committed, bundled as
  # BASE..TREE the way the workstation sends it: BASE `base`, TREE a commit of the work tree.
  defp lane_bundle(dir, base_commit \\ nil) do
    mirror = Path.join(dir, "srv/git/demo.git")
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{mirror} #{lane}))

    if base_commit do
      File.write!(Path.join(lane, "local.txt"), "never pushed\n")
      git(~w(add local.txt), cd: lane)
      git(~w(commit -q -m local), cd: lane)
    end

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
    %{tmp_dir: dir}
  end

  describe "deployment/FR-370/S1" do
    @describetag scenario: "deployment/FR-370/S1"

    test "the entry and both seats' clones exist, and the second converge changes nothing",
         %{tmp_dir: dir, first_converge: first} do
      assert first =~ ~r/changed=[1-9]/, first
      entry = Path.join(dir, "bin/lagrange-lane-gate")
      assert File.exists?(entry), first
      assert (File.stat!(entry).mode &&& 0o111) != 0

      body = File.read!(settings(dir))
      assert body =~ "LANE_GATE_CLONE=#{seat(dir, 1)}\n", body
      assert body =~ "LANE_GATE_SEATS=2\n", body
      assert body =~ "LANE_GATE_FLOOR=4\n", body
      assert body =~ "LANE_GATE_LAND_FLOOR=2\n", body
      assert body =~ "LANE_GATE_LAND_SEATS=0\n", body
      assert body =~ "LANE_GATE_LOGS=#{logs(dir)}\n", body

      for n <- [1, 2], do: assert(File.dir?(Path.join(seat(dir, n), ".git")), first)
      refute File.exists?(seat(dir, 3))

      {again, 0} = converge(dir)
      assert again =~ "changed=0", again
    end
  end

  describe "deployment/FR-370/S2" do
    @describetag scenario: "deployment/FR-370/S2"

    test "the gate runs on the bundled tree in the runs slice, streams, returns 0 and restores the clone",
         %{tmp_dir: dir} do
      %{bundle: bundle, base: base, tree: tree, commit: commit} = lane_bundle(dir)

      {out, 0} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert out =~ "precommit sees the lane's edit", out

      lines = log_lines(dir)
      started = Enum.find(lines, &(&1 =~ ~r/^systemd-run /))

      assert started =~ "unit=lagrange-lane-gate-demo-1 in #{seat(dir, 1)}",
             Enum.join(lines, "\n")

      assert started =~ " slice=lagrange-runs.slice ", started
      assert started =~ "pipe=1 wait=1", started

      assert Enum.any?(
               lines,
               &(&1 =~ ~r/^mix precommit in #{seat(dir, 1)} at #{commit} local_only=1$/)
             ),
             Enum.join(lines, "\n")

      assert git(~w(rev-parse HEAD), cd: seat(dir, 1)) == base
      refute File.exists?(Path.join(seat(dir, 1), "edit.txt"))
      refute File.exists?(Path.join(logs(dir), "lane-gate-demo-1.lock"))
      assert git(~w(for-each-ref refs/lane-gate), cd: seat(dir, 1)) == ""
    end

    test "a red gate's status is returned and the clone is restored all the same",
         %{tmp_dir: dir} do
      %{bundle: bundle, base: base} = lane_bundle(dir)
      File.touch!(Path.join(dir, "mix_fails"))

      {out, 3} = entry(dir, bundle)

      assert out =~ "** (Mix) precommit failed", out
      assert git(~w(rev-parse HEAD), cd: seat(dir, 1)) == base
      refute File.exists?(Path.join(seat(dir, 1), "edit.txt"))
    end
  end

  describe "deployment/FR-370/S3" do
    @describetag scenario: "deployment/FR-370/S3"

    defp hold(dir, n, label) do
      lock = Path.join(logs(dir), "lane-gate-demo-#{n}.lock")
      File.mkdir_p!(lock)
      File.write!(Path.join(lock, "pid"), System.pid() <> "\n")
      File.write!(Path.join(lock, "holder"), label <> "\n")
    end

    test "with both seats held a third tree exits 75 naming the holders and starts nothing",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      hold(dir, 1, "tree aaaa from lane-one")
      hold(dir, 2, "tree bbbb from lane-two")

      {out, 75} = entry(dir, bundle)

      assert out =~ "all 2 lane-gate seats of demo are busy", out
      assert out =~ "seat 1: tree aaaa from lane-one", out
      assert out =~ "seat 2: tree bbbb from lane-two", out
      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /)), out
    end

    test "a seat over the converged clones is never taken: the run is busy, not refused",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      env = seats!(dir, 3)
      File.rm_rf!(seat(dir, 3))
      hold(dir, 1, "tree aaaa from lane-one")
      hold(dir, 2, "tree bbbb from lane-two")

      {out, 75} = entry(dir, bundle, env)

      assert out =~ "all 3 lane-gate seats of demo are busy", out
      refute out =~ "no clone", out
      refute File.exists?(Path.join(logs(dir), "lane-gate-demo-3.lock"))
    end

    test "with a seat free and fewer idle cores than the floor it exits 75 naming both",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      hold(dir, 1, "tree aaaa from lane-one")
      File.write!(Path.join(dir, "loadavg"), "13.50 12.00 11.00 9/400 4321\n")

      {out, 75} = entry(dir, bundle)

      assert out =~ "2 idle cores of 16, below the floor of 4 (LANE_GATE_FLOOR, load 13.50;", out
      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /)), out
      refute File.exists?(Path.join(logs(dir), "lane-gate-demo-2.lock"))
    end

    test "a seat whose holder died is taken again", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      lock = Path.join(logs(dir), "lane-gate-demo-1.lock")
      File.mkdir_p!(lock)
      File.write!(Path.join(lock, "pid"), "999999\n")

      {out, 0} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 1 of demo runs tree", out
      assert Enum.any?(log_lines(dir), &(&1 =~ "systemctl --user stop lagrange-lane-gate-demo-1"))
    end
  end

  describe "deployment/FR-370/S4" do
    @describetag scenario: "deployment/FR-370/S4"

    test "a bundle over a commit the mirror does not hold is refused naming it, starting nothing",
         %{tmp_dir: dir} do
      %{bundle: bundle, base: base} = lane_bundle(dir, :unpushed)

      {out, code} = entry(dir, bundle)

      assert code not in [0, 75], out
      assert out =~ "the mirror does not hold #{base}", out
      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /)), out
      refute File.exists?(Path.join(logs(dir), "lane-gate-demo-1.lock"))
    end
  end

  describe "deployment/FR-422/S1" do
    @describetag scenario: "deployment/FR-422/S1"

    test "a prepush from a bundle runs inside the host's heavy queue and exits with its status",
         %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree, commit: commit} = lane_bundle(dir)
      File.write!(Path.join(dir, "heavy_exit"), "5\n")

      {out, 5} = entry(dir, bundle, [], ["prepush", "--grant=loop-train"])

      assert out =~ "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~
                   ~r/^mix gatehouse.heavy -- mix prepush in #{seat(dir, 1)} at #{commit} local_only=1$/)
             ),
             Enum.join(log_lines(dir), "\n")
    end

    test "a landing's step runs as mix gatehouse.step NAME --all inside the queue", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)

      {out, 0} = entry(dir, bundle, [], ["step:sobelow", "--class", "land"])

      assert out =~ "heavy runs gatehouse.heavy -- mix gatehouse.step sobelow --all", out
    end

    test "a prepush at the load ceiling is refused with 75, under the idle floor's place",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      File.write!(Path.join(dir, "loadavg"), "20.00 24.00 18.00 9/400 4321\n")

      {out, 75} = entry(dir, bundle, [], ["prepush", "--grant=loop-train"])

      assert out =~
               "load 24.00 at or over the ceiling 24 of 16 effective cores (16 vCPUs, 0% stolen)",
             out

      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /)), out
    end

    test "an unknown gate is refused with 2 and the heavy verbs reach the first clone's queue",
         %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)

      {out, 2} = entry(dir, bundle, [], ["deploy"])
      assert out =~ "deploy is not a gate", out

      {out, 0} = entry(dir, "/dev/null", [], ["heavy", "seat", "--json"])
      assert out =~ "heavy runs gatehouse.heavy seat --json", out

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ "mix gatehouse.heavy seat --json in #{seat(dir, 1)}")
             )
    end
  end

  # A live holder of seat N running `gate`: its lock names the gate, or only its key does, as a lock from before the
  # gate was written.
  defp hold_gate(dir, n, gate, how \\ :gate) do
    lock = Path.join(logs(dir), "lane-gate-demo-#{n}.lock")
    File.mkdir_p!(lock)
    File.write!(Path.join(lock, "pid"), System.pid() <> "\n")
    File.write!(Path.join(lock, "holder"), "tree t#{n} from lane-#{n}\n")

    case how do
      :gate -> File.write!(Path.join(lock, "gate"), gate <> "\n")
      :key -> File.write!(Path.join(lock, "key"), "t#{n} #{gate}\n")
    end
  end

  # The settings with `count` seats and a clone for each seat past the converged two.
  defp seats!(dir, count) do
    conf = Path.join(dir, "lane-gate-demo-#{count}.env")

    File.write!(
      conf,
      String.replace(File.read!(settings(dir)), "LANE_GATE_SEATS=2", "LANE_GATE_SEATS=#{count}")
    )

    mirror = Path.join(dir, "srv/git/demo.git")
    for n <- 3..count//1, do: git(~w(clone -q #{mirror} #{seat(dir, n)}))
    [{"LAGRANGE_LANE_GATE_CONF", conf}]
  end

  describe "testing/FR-1835/S2" do
    @describetag scenario: "testing/FR-1835/S2"

    test "a step with --files runs on those files, not --all", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)

      {out, 0} =
        entry(dir, bundle, [], ["step:format", "--files", "lib/a.ex,lib/b.ex", "--class", "land"])

      assert out =~
               "heavy runs gatehouse.heavy -- mix gatehouse.step format --files lib/a.ex,lib/b.ex",
             out

      refute out =~ "--all", out
    end

    test "a precommit-step with --files runs light on those files", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)

      {_out, 0} = entry(dir, bundle, [], ["precommit-step:format", "--files", "lib/a.ex"])

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ ~r/^mix gatehouse.step format --files lib\/a.ex in /)
             ),
             Enum.join(log_lines(dir), "\n")
    end

    test "--files outside the tree or on another gate is refused before any run", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)

      for args <- [
            ["step:format", "--files", "../etc/passwd"],
            ["step:format", "--files", "/etc/passwd"],
            ["step:format", "--files", "lib/a.ex;rm"],
            ["precommit", "--files", "lib/a.ex"]
          ] do
        {out, 2} = entry(dir, bundle, [], args)
        assert out =~ "lagrange-lane-gate: ", out
      end

      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix /)), Enum.join(log_lines(dir), "\n")
    end
  end

  describe "testing/FR-1835/S1" do
    @describetag scenario: "testing/FR-1835/S1"

    test "--keep-going reaches the gate's run as GATEHOUSE_KEEP_GOING=1", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)

      {out, 0} = entry(dir, bundle, [], ["precommit", "--keep-going"])

      assert out =~ "keep going 1", out
    end
  end

  describe "deployment/FR-527/S1" do
    @describetag scenario: "deployment/FR-527/S1"

    test "a precommit finds a seat while prepushes wait in the heavy queue", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      env = seats!(dir, 8)
      for n <- 1..6, do: hold_gate(dir, n, "prepush")
      hold_gate(dir, 7, "prepush", :key)

      {out, 0} = entry(dir, bundle, env)
      assert out =~ "lane-gate: seat 8 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert out =~ "precommit sees the lane's edit", out

      File.write!(Path.join(dir, "log"), "")
      {out, 75} = entry(dir, bundle, env, ["prepush", "--grant=loop-train"])

      assert out =~ "heavy gates hold 7 of 8 lane-gate seats of demo, one stays for light runs",
             out

      for n <- 1..7, do: assert(out =~ "seat #{n}: prepush tree t#{n} from lane-#{n}", out)
      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /)), out
      refute File.exists?(Path.join(logs(dir), "lane-gate-demo-8.lock"))
    end

    test "a lane's step beside a held heavy slot leaves the seat free for a light run", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)
      env = seats!(dir, 3)
      for n <- 1..2, do: hold_gate(dir, n, "prepush")

      for gate <- ["step:test", "precommit"] do
        {out, 0} = entry(dir, bundle, env, [gate])
        assert out =~ "lane-gate: seat 3 of demo runs tree", out
        refute File.exists?(Path.join(logs(dir), "lane-gate-demo-3.lock"))
      end

      refute Enum.any?(log_lines(dir), &(&1 =~ "gatehouse.heavy")),
             Enum.join(log_lines(dir), "\n")
    end

    test "a step counts as heavy, and a prepush takes a seat while heavy gates hold fewer", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)
      hold_gate(dir, 1, "step:sobelow")

      {out, 75} = entry(dir, bundle, [], ["prepush", "--grant=loop-train"])
      assert out =~ "heavy gates hold 1 of 2 lane-gate seats of demo", out

      env = seats!(dir, 3)
      {out, 0} = entry(dir, bundle, env, ["prepush", "--grant=loop-train"])
      assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
    end
  end

  describe "deployment/FR-527/S2" do
    @describetag scenario: "deployment/FR-527/S2"

    test "light runs may hold every seat", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      hold_gate(dir, 1, "precommit")

      {out, 0} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 2 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert out =~ "precommit sees the lane's edit", out
    end

    test "a repository with one seat lets a heavy gate take it", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      env = seats!(dir, 1)

      {out, 0} = entry(dir, bundle, env, ["prepush", "--grant=loop-train"])
      assert out =~ "lane-gate: seat 1 of demo runs tree", out
      assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
    end
  end

  describe "testing/FR-1476/S1" do
    @describetag scenario: "testing/FR-1476/S1"

    for gate <- ["precommit-step:test", "step:test"] do
      @tag gate: gate
      test "#{gate} of a lane runs on a busy check host at once", %{tmp_dir: dir, gate: gate} do
        %{bundle: bundle, tree: tree, commit: commit} = lane_bundle(dir)
        env = seats!(dir, 3)
        for n <- 1..2, do: hold_gate(dir, n, "prepush")
        # The five-minute load is at the heavy ceiling; the one-minute load leaves 12 idle cores.
        File.write!(Path.join(dir, "loadavg"), "4.00 24.00 18.00 9/400 4321\n")

        {out, 75} = entry(dir, bundle, env, ["prepush", "--grant=loop-train"])
        assert out =~ "heavy gates hold 2 of 3 lane-gate seats of demo", out

        File.write!(Path.join(dir, "log"), "")
        {out, 0} = entry(dir, bundle, env, [gate])

        assert out =~ "lane-gate: seat 3 of demo runs tree #{tree} in lagrange-runs.slice", out
        refute out =~ "heavy runs", out

        assert Enum.any?(
                 log_lines(dir),
                 &(&1 =~
                     ~r/^mix gatehouse.step test --all in #{seat(dir, 3)} at #{commit} local_only=1$/)
               ),
               Enum.join(log_lines(dir), "\n")

        refute Enum.any?(log_lines(dir), &(&1 =~ "gatehouse.heavy")),
               Enum.join(log_lines(dir), "\n")
      end
    end

    test "a precommit step keeps the precommit's idle floor and names its step", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      File.write!(Path.join(dir, "loadavg"), "13.50 12.00 11.00 9/400 4321\n")

      {out, 75} = entry(dir, bundle, [], ["precommit-step:test"])
      assert out =~ "2 idle cores of 16, below the floor of 4", out

      {out, 2} = entry(dir, bundle, [], ["precommit-step:"])
      assert out =~ "precommit-step: names no step", out
      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /)), out
    end
  end

  describe "testing/FR-1476/S2" do
    @describetag scenario: "testing/FR-1476/S2"

    test "a prepush step reruns in the heavy queue", %{tmp_dir: dir} do
      %{bundle: bundle, commit: commit} = lane_bundle(dir)

      {out, 0} = entry(dir, bundle, [], ["step:test", "--class", "land"])

      assert out =~ "heavy runs gatehouse.heavy -- mix gatehouse.step test --all", out

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~
                   ~r/^mix gatehouse.heavy -- mix gatehouse.step test --all in #{seat(dir, 1)} at #{commit} local_only=1$/)
             ),
             Enum.join(log_lines(dir), "\n")
    end
  end

  # The lane's commit pushed as the mirror's default branch tip, so its prepush is a main prove.
  defp main_bundle(dir) do
    lane = lane_bundle(dir)

    git(["push", "-q", Path.join(dir, "srv/git/demo.git"), "#{lane.commit}:refs/heads/develop"],
      cd: Path.join(dir, "lane")
    )

    lane
  end

  # Moves the mirror's default branch past the lane's commit.
  defp move_main(dir, commit) do
    lane = Path.join(dir, "lane")
    tree = git(["rev-parse", "#{commit}^{tree}"], cd: lane)
    next = git(["commit-tree", tree, "-p", commit, "-m", "next main"], cd: lane)

    git(["push", "-q", Path.join(dir, "srv/git/demo.git"), "#{next}:refs/heads/develop"],
      cd: lane
    )
  end

  defp prove_mark(dir), do: Path.join(logs(dir), "lane-gate-demo-main-prove")

  defp until_waiting(dir, n \\ 300) do
    cond do
      File.exists?(prove_mark(dir)) ->
        :ok

      n == 0 ->
        flunk("the main prove never waited")

      true ->
        Process.sleep(100)
        until_waiting(dir, n - 1)
    end
  end

  describe "deployment/FR-1678/S1" do
    @describetag scenario: "deployment/FR-1678/S1"

    test "a main prove waits for a seat, others yield to it, and it takes the next free seat",
         %{tmp_dir: dir} do
      %{bundle: bundle, commit: commit} = main_bundle(dir)
      env = seats!(dir, 3) ++ [{"LANE_GATE_POLL_S", "1"}]
      for n <- 1..2, do: hold_gate(dir, n, "step:affected")
      hold_gate(dir, 3, "precommit")

      prove =
        Task.async(fn -> entry(dir, bundle, env, ["prepush", "--grant=loop-train", "--wait"]) end)

      until_waiting(dir)

      {out, 75} = entry(dir, bundle, env, ["step:affected"])
      assert out =~ "the prove of main #{commit} waits for the next free seat and goes first", out

      File.rm_rf!(Path.join(logs(dir), "lane-gate-demo-1.lock"))
      {out, 0} = Task.await(prove, 120_000)

      assert out =~ "all 3 lane-gate seats of demo are busy", out
      assert out =~ "the prove of main #{commit} waits for the next free seat", out
      assert out =~ "heavy runs gatehouse.heavy -- mix prepush", out
      refute File.exists?(prove_mark(dir))
    end
  end

  describe "deployment/FR-1678/S2" do
    @describetag scenario: "deployment/FR-1678/S2"

    test "a waiting main prove whose main moved on ends superseded with 75", %{tmp_dir: dir} do
      %{bundle: bundle, commit: commit} = main_bundle(dir)
      env = seats!(dir, 3) ++ [{"LANE_GATE_POLL_S", "1"}]
      for n <- 1..3, do: hold_gate(dir, n, "step:affected")

      prove =
        Task.async(fn -> entry(dir, bundle, env, ["prepush", "--grant=loop-train", "--wait"]) end)

      until_waiting(dir)
      move_main(dir, commit)

      {out, 75} = Task.await(prove, 120_000)
      assert out =~ "lane-gate: main moved on from #{commit}; this prove is superseded", out
      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /)), out
      refute File.exists?(prove_mark(dir))
    end

    test "a prepush of a commit that is not the main tip keeps the light seat rule", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)
      hold_gate(dir, 1, "step:affected")

      {out, 75} = entry(dir, bundle, [], ["prepush", "--grant=loop-train", "--wait"])
      assert out =~ "heavy gates hold 1 of 2 lane-gate seats of demo", out
      refute File.exists?(prove_mark(dir))
    end
  end

  defp precommits(dir), do: Enum.count(log_lines(dir), &(&1 =~ ~r/^mix precommit /))

  describe "deployment/FR-1680/S1" do
    @describetag scenario: "deployment/FR-1680/S1"

    test "a green tree and gate on the same main are answered from the kept verdict", %{
      tmp_dir: dir
    } do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)

      {_out, 0} = entry(dir, bundle)
      {out, 0} = entry(dir, bundle)

      assert out =~
               ~r/lane-gate: tree #{tree} passed gate precommit on main [0-9a-f]{40}; answered/,
             out

      assert out =~ "precommit sees the lane's edit", out
      assert precommits(dir) == 1

      move_main(dir, git(~w(rev-parse HEAD), cd: Path.join(dir, "lane")))
      {out, 0} = entry(dir, bundle)
      refute out =~ "answered from that verdict", out
      assert precommits(dir) == 2
    end
  end

  describe "deployment/FR-1680/S2" do
    @describetag scenario: "deployment/FR-1680/S2"

    test "a red run keeps no verdict and the next claim runs again", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      File.write!(Path.join(dir, "mix_fails"), "")

      {_out, 3} = entry(dir, bundle)
      File.rm!(Path.join(dir, "mix_fails"))
      {out, 0} = entry(dir, bundle)

      refute out =~ "answered from that verdict", out
      assert precommits(dir) == 2
    end
  end

  # The settings with LANE_GATE_LAND_FLOOR set to `land_floor`.
  defp land_floor!(dir, land_floor) do
    conf = Path.join(dir, "lane-gate-demo-land.env")

    File.write!(
      conf,
      String.replace(
        File.read!(settings(dir)),
        "LANE_GATE_LAND_FLOOR=2",
        "LANE_GATE_LAND_FLOOR=#{land_floor}"
      )
    )

    [{"LAGRANGE_LANE_GATE_CONF", conf}]
  end

  defp started?(dir), do: Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /))

  describe "deployment/FR-2027/S1" do
    @describetag scenario: "deployment/FR-2027/S1"

    test "a landing's precommit runs on 3 idle cores and another light gate is refused", %{
      tmp_dir: dir
    } do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      File.write!(Path.join(dir, "loadavg"), "13.00 12.00 11.00 9/400 4321\n")

      {out, 75} = entry(dir, bundle, [], ["precommit"])
      assert out =~ "3 idle cores of 16, below the floor of 4 (LANE_GATE_FLOOR, load 13.00;", out
      refute started?(dir), out

      {out, 75} = entry(dir, bundle, [], ["precommit", "--class", "lane"])
      assert out =~ "below the floor of 4 (LANE_GATE_FLOOR", out

      assert entry(dir, "/dev/null", [], ["seats"]) ==
               {"lane-gate: 0 of 2 seats of demo free\n", 0}

      assert entry(dir, "/dev/null", [], ["seats", "--class", "land"]) ==
               {"lane-gate: 2 of 2 seats of demo free\n", 0}

      {out, 0} = entry(dir, bundle, [], ["precommit", "--class", "land"])
      assert out =~ "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert out =~ "precommit sees the lane's edit", out
    end

    test "a landing's light gate below its own floor is refused naming LANE_GATE_LAND_FLOOR", %{
      tmp_dir: dir
    } do
      %{bundle: bundle} = lane_bundle(dir)
      File.write!(Path.join(dir, "loadavg"), "15.00 12.00 11.00 9/400 4321\n")

      {out, 75} = entry(dir, bundle, [], ["precommit-step:credo", "--class", "land", "--urgent"])

      assert out =~ "1 idle cores of 16, below the floor of 2 (LANE_GATE_LAND_FLOOR, load 15.00;",
             out

      refute started?(dir), out
    end
  end

  describe "deployment/FR-2027/S2" do
    @describetag scenario: "deployment/FR-2027/S2"

    test "a landing's prepush at the load ceiling is refused as before", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      File.write!(Path.join(dir, "loadavg"), "13.00 24.00 18.00 9/400 4321\n")

      {out, 75} = entry(dir, bundle, [], ["prepush", "--grant=loop-train", "--class", "land"])

      assert out =~ "load 24.00 at or over the ceiling 24 of 16 effective cores", out
      refute out =~ "idle cores", out
      refute started?(dir), out
    end
  end

  describe "deployment/FR-2027/S3" do
    @describetag scenario: "deployment/FR-2027/S3"

    test "a landing floor above the floor counts as the floor", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      env = land_floor!(dir, 8)
      File.write!(Path.join(dir, "loadavg"), "11.00 12.00 11.00 9/400 4321\n")

      {out, 0} = entry(dir, bundle, env, ["precommit", "--class", "land"])
      assert out =~ "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice", out

      File.rm_rf!(Path.join(logs(dir), "lane-gate-demo-green"))
      File.write!(Path.join(dir, "loadavg"), "13.00 12.00 11.00 9/400 4321\n")
      {out, 75} = entry(dir, bundle, env, ["precommit", "--class", "land"])
      assert out =~ "3 idle cores of 16, below the floor of 4 (LANE_GATE_LAND_FLOOR", out
    end
  end

  # The settings of `count` seats with LANE_GATE_LAND_SEATS=`kept`.
  defp land_seats!(dir, count, kept) do
    [{"LAGRANGE_LANE_GATE_CONF", conf}] = seats!(dir, count)
    File.write!(conf, File.read!(conf) <> "LANE_GATE_LAND_SEATS=#{kept}\n")
    [{"LAGRANGE_LANE_GATE_CONF", conf}]
  end

  defp land_waiting(dir, n \\ 300) do
    cond do
      Path.wildcard(Path.join(logs(dir), "lane-gate-demo-land-wait/*")) != [] ->
        :ok

      n == 0 ->
        flunk("the landing never waited")

      true ->
        Process.sleep(100)
        land_waiting(dir, n - 1)
    end
  end

  describe "a landing check" do
    test "runs below its idle floor while a lane run holds a seat", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      File.write!(Path.join(dir, "loadavg"), "15.00 12.00 11.00 9/400 4321\n")
      hold_gate(dir, 1, "precommit")

      {out, 75} = entry(dir, bundle, [], ["precommit"])
      assert out =~ "1 idle cores of 16, below the floor of 4 (LANE_GATE_FLOOR", out

      assert entry(dir, "/dev/null", [], ["seats", "--class", "land"]) ==
               {"lane-gate: 1 of 2 seats of demo free\n", 0}

      {out, 0} = entry(dir, bundle, [], ["precommit", "--class", "land"])
      assert out =~ "lane-gate: seat 2 of demo runs tree #{tree} in lagrange-runs.slice", out
    end

    test "takes a seat kept from lane claims", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      env = land_seats!(dir, 3, 1)
      for n <- 1..2, do: hold_gate(dir, n, "precommit")

      {out, 75} = entry(dir, bundle, env, ["precommit"])

      assert out =~
               "1 free lane-gate seats of demo are kept for landings (LANE_GATE_LAND_SEATS=1)",
             out

      assert entry(dir, "/dev/null", env, ["seats"]) ==
               {"lane-gate: 0 of 3 seats of demo free\n", 0}

      {out, 0} = entry(dir, bundle, env, ["precommit", "--class", "land"])
      assert out =~ "lane-gate: seat 3 of demo runs tree #{tree} in lagrange-runs.slice", out
    end

    test "waits for the next free seat while lane claims yield to it", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)
      env = [{"LANE_GATE_POLL_S", "1"}]
      for n <- 1..2, do: hold_gate(dir, n, "precommit")

      land = Task.async(fn -> entry(dir, bundle, env, ["precommit", "--class", "land"]) end)
      land_waiting(dir)

      {out, 75} = entry(dir, bundle, env, ["precommit"])
      assert out =~ "a landing check waits for the next free seat and goes first", out

      File.rm_rf!(Path.join(logs(dir), "lane-gate-demo-2.lock"))
      {out, 0} = Task.await(land, 120_000)

      assert out =~ "all 2 lane-gate seats of demo are busy", out
      assert out =~ "this landing check waits for the next free seat", out
      assert out =~ "lane-gate: seat 2 of demo runs tree #{tree} in lagrange-runs.slice", out
      assert Path.wildcard(Path.join(logs(dir), "lane-gate-demo-land-wait/*")) == []
    end

    test "marks its heavy run as a landing for the heavy queue", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)

      {out, 0} = entry(dir, bundle, [], ["step:test", "--class", "land"])
      assert out =~ "heavy class land", out

      {out, 0} = entry(dir, bundle, [], ["prepush", "--grant=loop-train"])
      assert out =~ "heavy class lane", out
    end
  end

  describe "deployment/FR-1681/S1" do
    @describetag scenario: "deployment/FR-1681/S1"

    test "a claim takes the free seat whose clone sits on the bundle's base", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = lane_bundle(dir)

      git(~w(-c user.name=t -c user.email=t@l commit -q --allow-empty -m elsewhere),
        cd: seat(dir, 1)
      )

      {out, 0} = entry(dir, bundle)
      assert out =~ "lane-gate: seat 2 of demo runs tree #{tree} in lagrange-runs.slice", out
    end
  end

  describe "deployment/FR-9171/S1" do
    @describetag scenario: "deployment/FR-9171/S1"

    test "a claim takes the free seat on the base whose deps match the bundle's mix.lock",
         %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree, commit: commit} = lane_bundle(dir)
      pin = git(["rev-parse", "#{commit}:mix.lock"], cd: Path.join(dir, "lane"))
      File.mkdir_p!(Path.join(seat(dir, 2), "deps"))
      File.write!(Path.join(seat(dir, 2), "deps/.lock-hash"), pin <> "\n")

      {out, 0} = entry(dir, bundle)
      assert out =~ "lane-gate: seat 2 of demo runs tree #{tree} in lagrange-runs.slice", out
    end
  end

  describe "deployment/FR-9173/S1" do
    @describetag scenario: "deployment/FR-9173/S1"

    test "a precommit's VMs get the host's cores over the light weight", %{tmp_dir: dir} do
      %{bundle: bundle} = lane_bundle(dir)
      body = File.read!(settings(dir))
      assert body =~ "LANE_GATE_LIGHT_WEIGHT=4\n", body
      assert body =~ "LANE_GATE_HEAVY_WEIGHT=13\n", body

      {out, 0} = entry(dir, bundle)
      assert out =~ ~r/^budget [1-9][0-9]* over 4$/m, out
    end
  end
end
