# protects: deployment/FR-533 and deployment/FR-534, a detached lane-gate run that cannot start now waits in its
# repository's queue in arrival order, a later entry does not pass it, the same tree is queued once, a load over the
# ceiling queues too, and a queued run shows its place, can be cancelled and expires once nobody asks for it;
# deployment/FR-12314, a fault of the entry before it has a seat is exit 75, never 1
defmodule LagrangeHost.LoopHostLaneGateQueueTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stubs of loop_host_lane_gate_detach_test.exs: `mix` runs STUB_GATE for a precommit and a heavy run, and
  # systemd-run without --wait starts its command in the background, detached from the caller, and returns at once.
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
    echo "mix $* in $(pwd) at $(git rev-parse HEAD 2>/dev/null)" >> "$STUB_LOG"
    if [ "$1" = precommit ] || [ "$1" = gatehouse.heavy ]; then
      [ -r "$STUB_GATE" ] && . "$STUB_GATE"
    fi
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-16}"
|,
    "systemd-run" => ~S|#!/bin/bash
wait=""
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --wait) wait=1 ;;
  esac
  shift
done
echo "systemd-run unit=$unit wait=$wait" >> "$STUB_LOG"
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
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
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
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp lock(dir, n), do: Path.join(logs(dir), "lane-gate-demo-#{n}.lock")
  defp run_dir(dir, id), do: Path.join(logs(dir), "lane-gate-demo-runs/#{id}")
  defp queue(dir), do: Path.join(logs(dir), "lane-gate-demo-queue")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp timeless_settings(dir) do
    kept =
      Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(&(&1 =~ ~r/^LANE_GATE_(MAX_S_[A-Z]+|ORPHAN_S|MAX_QUEUE_S)=/))

    File.write!(Path.join(dir, "lane-gate-demo.env"), Enum.join(kept, "\n"))
  end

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
      env: extra ++ env(dir)
    )
  end

  defp env(dir) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_UNITS", Path.join(dir, "units")},
      {"STUB_GATE", Path.join(dir, "gate.sh")},
      {"STUB_CORES", "32"},
      {"LANE_GATE_POLL_S", "1"},
      {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
      {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "lane-gate-demo.env")},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp gate(dir, body), do: File.write!(Path.join(dir, "gate.sh"), body)

  # Tree `name`: the mirror's develop with `edit.txt` reading `name`, bundled over develop; returns the bundle and the
  # commit the seat's clone checks out.
  defp lane_bundle(dir, name) do
    mirror = Path.join(dir, "srv/git/demo.git")
    lane = Path.join(dir, "lane-#{name}")
    git(~w(clone -q --branch develop #{mirror} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "tree #{name}\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree #{name}"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    bundle = Path.join(dir, "#{name}.bundle")
    git(["bundle", "create", bundle, "#{base}..refs/lane-gate/t"], cd: lane)
    %{bundle: bundle, commit: commit}
  end

  # Seat `n` held by a precommit of another tree, a live process that ends after `seconds`.
  defp hold(dir, n, seconds) do
    port = Port.open({:spawn_executable, "/bin/sleep"}, args: [Integer.to_string(seconds)])
    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", Integer.to_string(pid)], stderr_to_stdout: true) end)
    File.mkdir_p!(Path.join(lock(dir, n), "clients"))
    File.write!(Path.join(lock(dir, n), "pid"), "#{pid}\n")
    File.write!(Path.join(lock(dir, n), "gate"), "precommit\n")
    File.write!(Path.join(lock(dir, n), "holder"), "tree hhh#{n} from elsewhere\n")
    pid
  end

  defp release(pid),
    do: System.cmd("kill", ["-9", Integer.to_string(pid)], stderr_to_stdout: true)

  defp queued(dir, bundle, gate, extra \\ []) do
    {out, status} = entry(dir, bundle, String.split(gate) ++ ["--detach"], extra)
    assert status == 0, out

    [_, id, place] =
      Regex.run(~r/^lane-gate: run (\S+) of demo queued (\d+)$/m, out) || flunk(out)

    # A run left queued would write into the next test's directory.
    on_exit(fn -> exited?(dir, id) || entry(dir, "/dev/null", ["cancel", id]) end)
    {id, String.to_integer(place), out}
  end

  defp eventually(fun, tenths \\ 600) do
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

  defp seated?(dir, id) do
    case File.read(Path.join(run_dir(dir, id), "entry.log")) do
      {:ok, log} -> log =~ ~r/^lane-gate: seat \d of demo runs tree /m
      _ -> false
    end
  end

  defp exited?(dir, id), do: File.exists?(Path.join(run_dir(dir, id), "exit"))

  # The order the gates of `commits` ran in, from the stub log.
  defp gate_order(dir, commits) do
    for line <- log_lines(dir),
        line =~ ~r/^mix (precommit|gatehouse\.heavy)/,
        commit <- commits,
        String.ends_with?(line, " at " <> commit),
        do: commit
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
    File.write!(Path.join(dir, "loadavg"), "0.50 0.40 0.30 1/100 1234\n")
    File.write!(Path.join(dir, "log"), "")
    timeless_settings(dir)
    File.mkdir_p!(Path.join(dir, "units"))
    %{tmp_dir: dir}
  end

  describe "deployment/FR-533/S1" do
    @describetag scenario: "deployment/FR-533/S1"

    test "detaches behind held seats are queued in arrival order and run in their turn", %{
      tmp_dir: dir
    } do
      a = lane_bundle(dir, "a")
      b = lane_bundle(dir, "b")
      gate(dir, "sleep 1\n")
      hold(dir, 1, 4)
      hold(dir, 2, 6)

      {ra, 1, _} = queued(dir, a.bundle, "precommit")
      Process.sleep(1_000)
      {rb, 2, _} = queued(dir, b.bundle, "precommit")

      eventually(fn -> exited?(dir, ra) and exited?(dir, rb) end)
      assert seated?(dir, ra) and seated?(dir, rb)
      assert gate_order(dir, [a.commit, b.commit]) == [a.commit, b.commit]
      assert File.ls!(queue(dir)) == []
    end
  end

  describe "deployment/FR-533/S2" do
    @describetag scenario: "deployment/FR-533/S2"

    test "an attached entry after a queued run does not take the seat that frees", %{tmp_dir: dir} do
      a = lane_bundle(dir, "a")
      c = lane_bundle(dir, "c")
      gate(dir, "sleep 1\n")
      first = hold(dir, 1, 60)
      hold(dir, 2, 60)

      {ra, 1, _} = queued(dir, a.bundle, "precommit")
      release(first)
      {out, 75} = entry(dir, c.bundle, ["precommit"])

      assert out =~ "seat 2: tree hhh2 from elsewhere", out
      eventually(fn -> seated?(dir, ra) end)
      refute c.commit in gate_order(dir, [c.commit])
    end
  end

  describe "deployment/FR-533/S3" do
    @describetag scenario: "deployment/FR-533/S3"

    test "the same tree sent twice more is queued once", %{tmp_dir: dir} do
      a = lane_bundle(dir, "a")
      gate(dir, "sleep 1\n")
      hold(dir, 1, 60)
      hold(dir, 2, 60)

      {r, 1, _} = queued(dir, a.bundle, "precommit")
      {^r, 1, _} = queued(dir, a.bundle, "precommit")
      {^r, 1, out} = queued(dir, a.bundle, "precommit")

      assert out =~ "lane-gate: run #{r} of demo queued 1", out
      assert [_one] = File.ls!(queue(dir))
      assert File.ls!(Path.join(logs(dir), "lane-gate-demo-runs")) == [r]
    end
  end

  describe "deployment/FR-533/S4" do
    @describetag scenario: "deployment/FR-533/S4"

    test "a load over the ceiling queues a detach, which starts once the load falls", %{
      tmp_dir: dir
    } do
      a = lane_bundle(dir, "a")
      gate(dir, "sleep 1\n")
      File.write!(Path.join(dir, "loadavg"), "58.00 58.00 50.00 3/900 1234\n")

      {r, 1, _} = queued(dir, a.bundle, "prepush --grant=loop-train")
      Process.sleep(2_000)
      refute seated?(dir, r)

      File.write!(Path.join(dir, "loadavg"), "20.00 20.00 30.00 3/900 1234\n")
      eventually(fn -> seated?(dir, r) end)
      eventually(fn -> exited?(dir, r) end)
      assert gate_order(dir, [a.commit]) == [a.commit]
    end
  end

  defp status(dir, id) do
    {out, 0} = entry(dir, "/dev/null", ["status", id])

    [_, state] =
      Regex.run(~r/^lane-gate: run #{id} of demo, gate \S+, tree \S+, (.+)$/m, out) || flunk(out)

    state
  end

  describe "deployment/FR-534/S1" do
    @describetag scenario: "deployment/FR-534/S1"

    test "status shows a queued run's place as it moves, and heavy status lists the queue", %{
      tmp_dir: dir
    } do
      a = lane_bundle(dir, "a")
      b = lane_bundle(dir, "b")
      gate(dir, "sleep 30\n")
      first = hold(dir, 1, 60)
      hold(dir, 2, 60)

      {r1, 1, _} = queued(dir, a.bundle, "precommit")
      {r2, 2, _} = queued(dir, b.bundle, "precommit")
      assert status(dir, r2) == "queued 2"

      {heavy, 0} = entry(dir, "/dev/null", ["heavy", "status"])

      assert heavy =~
               ~r/^lane-gate: queued 1: run #{r1} of demo, gate precommit, tree \S+, \d+ s$/m,
             heavy

      assert heavy =~
               ~r/^lane-gate: queued 2: run #{r2} of demo, gate precommit, tree \S+, \d+ s$/m,
             heavy

      release(first)
      eventually(fn -> seated?(dir, r1) end)
      assert status(dir, r2) == "queued 1"
    end
  end

  describe "deployment/FR-534/S2" do
    @describetag scenario: "deployment/FR-534/S2"

    test "a cancel removes a queued run, which never starts", %{tmp_dir: dir} do
      a = lane_bundle(dir, "a")
      b = lane_bundle(dir, "b")
      gate(dir, "sleep 1\n")
      first = hold(dir, 1, 60)
      second = hold(dir, 2, 60)

      {r1, 1, _} = queued(dir, a.bundle, "precommit")
      {r2, 2, _} = queued(dir, b.bundle, "precommit")

      {_out, 0} = entry(dir, "/dev/null", ["cancel", r1])
      assert status(dir, r1) == "cancelled"
      assert status(dir, r2) == "queued 1"

      release(first)
      release(second)
      eventually(fn -> exited?(dir, r2) end)
      assert gate_order(dir, [a.commit, b.commit]) == [b.commit]
      assert File.read!(Path.join(run_dir(dir, r1), "exit")) == "130\n"
    end
  end

  describe "deployment/FR-534/S3" do
    @describetag scenario: "deployment/FR-534/S3"

    test "a run queued past LANE_GATE_MAX_QUEUE_S expires with 75, naming the holders", %{
      tmp_dir: dir
    } do
      a = lane_bundle(dir, "a")
      gate(dir, "sleep 1\n")
      hold(dir, 1, 20)
      hold(dir, 2, 20)

      {r1, 1, _} = queued(dir, a.bundle, "precommit", [{"LANE_GATE_MAX_QUEUE_S", "2"}])
      Process.sleep(3_000)

      eventually(fn -> exited?(dir, r1) end)
      assert File.read!(Path.join(run_dir(dir, r1), "exit")) == "75\n"
      assert status(dir, r1) == "expired"
      log = File.read!(Path.join(run_dir(dir, r1), "entry.log"))

      assert log =~
               "waited 2 s in the queue for a seat; expired: all 2 lane-gate seats of demo are busy: seat 1: tree hhh1",
             log

      assert {_, 75} = entry(dir, "/dev/null", ["attach", r1])
      refute a.commit in gate_order(dir, [a.commit])
    end

    test "an attach whose client is gone holds no place", %{tmp_dir: dir} do
      a = lane_bundle(dir, "a")
      gate(dir, "sleep 1\n")
      hold(dir, 1, 60)
      hold(dir, 2, 60)
      {r1, 1, _} = queued(dir, a.bundle, "precommit", [{"LANE_GATE_MAX_QUEUE_S", "3"}])

      {_, 0} =
        System.cmd(
          "sh",
          ["-c", ~S|"$0" demo attach "$1" > /dev/null 2>&1 < /dev/null & sleep 2|] ++
            [Path.join(dir, "bin/lagrange-lane-gate"), r1],
          env: env(dir)
        )

      eventually(fn -> exited?(dir, r1) end, 200)
      assert status(dir, r1) == "expired"
    end

    test "the role writes the queue's bound into the settings", %{tmp_dir: dir} do
      settings = File.read!(Path.join(home(dir), ".config/lagrange/lane-gate-demo.env"))
      assert settings =~ ~r/^LANE_GATE_MAX_QUEUE_S=3600$/m, settings
    end
  end

  describe "deployment/FR-534/S4" do
    @describetag scenario: "deployment/FR-534/S4"

    test "a run a client waits on or sends again keeps its place past the bound", %{tmp_dir: dir} do
      a = lane_bundle(dir, "a")
      b = lane_bundle(dir, "b")
      gate(dir, "sleep 1\n")
      first = hold(dir, 1, 60)
      hold(dir, 2, 60)
      bound = [{"LANE_GATE_MAX_QUEUE_S", "3"}]

      {r1, 1, _} = queued(dir, a.bundle, "precommit", bound)
      {r2, 2, _} = queued(dir, b.bundle, "precommit", bound)
      waiter = Task.async(fn -> entry(dir, "/dev/null", ["attach", r1]) end)

      for _ <- 1..4 do
        Process.sleep(1_500)
        assert {^r2, 2, _} = queued(dir, b.bundle, "precommit", bound)
      end

      release(first)
      assert {_, 0} = entry(dir, "/dev/null", ["attach", r2])
      assert {out, 0} = Task.await(waiter, 60_000)
      assert out =~ "lane-gate: run #{r1} of demo, gate precommit"
      assert gate_order(dir, [a.commit, b.commit]) == [a.commit, b.commit]
    end
  end

  describe "deployment/FR-12314/S1" do
    @describetag scenario: "deployment/FR-12314/S1"

    test "a queue longer than a pipe holds is read to its end", %{tmp_dir: dir} do
      a = lane_bundle(dir, "a")
      hold(dir, 1, 60)
      hold(dir, 2, 60)
      {r1, 1, _} = queued(dir, a.bundle, "precommit")
      later = System.os_time(:second) + 60

      for n <- 1..20 do
        name = "3#{String.pad_leading("#{later + n}", 12, "0")}-other-#{n}"
        File.write!(Path.join(queue(dir), name), "mix:#{String.duplicate("A", 9_000)} tree#{n}\n")
      end

      assert {^r1, 1, out} = queued(dir, a.bundle, "precommit")
      refute out =~ "Broken pipe"
    end
  end

  describe "deployment/FR-12314/S2" do
    @describetag scenario: "deployment/FR-12314/S2"

    test "an entry a fault ends before its seat exits 75 and says that nothing ran", %{
      tmp_dir: dir
    } do
      a = lane_bundle(dir, "a")
      hold(dir, 1, 60)
      hold(dir, 2, 60)
      File.write!(queue(dir), "a file where the queue belongs")

      assert {out, 75} = entry(dir, a.bundle, ["precommit", "--detach"])
      assert out =~ "a fault ended this entry before it had a seat; nothing ran", out
      assert gate_order(dir, [a.commit]) == []
    end
  end
end
