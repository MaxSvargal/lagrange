# protects: coding-loop/FR-1970, a freed lane-gate seat goes to the oldest waiting run of the highest class its caller
# named, `main` before `land` (urgent first) before `lane`, and a ref name sets no class
defmodule LagrangeHost.LoopHostLaneGateClassTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stubs of loop_host_lane_gate_queue_test.exs: `mix` runs STUB_GATE for a precommit, and systemd-run without
  # --wait starts its command in the background and returns at once.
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
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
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

  defp timeless_settings(dir) do
    kept =
      Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(&(&1 =~ ~r/^LANE_GATE_(MAX_S_[A-Z]+|ORPHAN_S|MAX_QUEUE_S)=/))

    File.write!(Path.join(dir, "lane-gate-demo.env"), Enum.join(kept, "\n"))
  end

  defp entry(dir, stdin, args) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        stdin | args
      ],
      stderr_to_stdout: true,
      env: [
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
    )
  end

  # Tree `name`: the mirror's develop with `edit.txt` reading `name`, bundled over develop. With `ref`, the commit is
  # also pushed to the mirror as that branch.
  defp lane_bundle(dir, name, ref \\ nil) do
    mirror = Path.join(dir, "srv/git/demo.git")
    lane = Path.join(dir, "lane-#{name}")
    git(~w(clone -q --branch develop #{mirror} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "tree #{name}\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree #{name}"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    if ref, do: git(["push", "-q", "origin", "#{commit}:refs/heads/#{ref}"], cd: lane)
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

  defp queued(dir, bundle, flags) do
    {out, status} = entry(dir, bundle, ["precommit" | flags] ++ ["--detach"])
    assert status == 0, out
    [_, id] = Regex.run(~r/^lane-gate: run (\S+) of demo queued \d+$/m, out) || flunk(out)
    id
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

  defp exited?(dir, id), do: File.exists?(Path.join(run_dir(dir, id), "exit"))

  # The order the gates of `commits` ran in, from the stub log.
  defp gate_order(dir, commits) do
    for line <- dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true),
        line =~ ~r/^mix precommit/,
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
    gate = Path.join(dir, "gate.sh")
    File.write!(gate, "sleep 1\n")
    hold(dir, 1, 120)
    %{tmp_dir: dir, seat: hold(dir, 2, 120)}
  end

  @tag scenario: "coding-loop/FR-1970/S1"
  test "a prove of main takes the next seat, then land, then lane", %{tmp_dir: dir, seat: seat} do
    lane = lane_bundle(dir, "lane")
    land = lane_bundle(dir, "land")
    urgent = lane_bundle(dir, "urgent")
    main = lane_bundle(dir, "main")

    ids = [
      queued(dir, lane.bundle, []),
      queued(dir, land.bundle, ["--class", "land"]),
      queued(dir, urgent.bundle, ["--class", "land", "--urgent"]),
      queued(dir, main.bundle, ["--class=main"])
    ]

    release(seat)
    eventually(fn -> Enum.all?(ids, &exited?(dir, &1)) end)

    commits = [main.commit, urgent.commit, land.commit, lane.commit]

    assert gate_order(dir, commits) == commits,
           Enum.map_join(ids, "\n", fn id ->
             for f <- ~w(entry.log exit state),
                 p = Path.join(run_dir(dir, id), f),
                 File.exists?(p),
                 do: "#{id} #{f}: #{File.read!(p)}"
           end)
  end

  @tag scenario: "coding-loop/FR-1970/S2"
  test "a run at the tip of a hotfix branch without --class waits as a lane run", %{
    tmp_dir: dir,
    seat: seat
  } do
    hotfix = lane_bundle(dir, "hotfix", "hotfix/x")
    land = lane_bundle(dir, "land")

    ids = [queued(dir, hotfix.bundle, []), queued(dir, land.bundle, ["--class", "land"])]

    release(seat)
    eventually(fn -> Enum.all?(ids, &exited?(dir, &1)) end)

    assert gate_order(dir, [hotfix.commit, land.commit]) == [land.commit, hotfix.commit]
  end

  test "a class it does not know and --urgent outside land are refused", %{tmp_dir: dir} do
    a = lane_bundle(dir, "a")

    {out, 2} = entry(dir, a.bundle, ["precommit", "--class", "train", "--detach"])
    assert out =~ "--class takes main, land or lane, not train", out

    {out, 2} = entry(dir, a.bundle, ["precommit", "--urgent", "--detach"])
    assert out =~ "--urgent goes with --class land", out
  end
end
