# protects: deployment/FR-535/S1 and S2, a gate VM of the account outside every unit whose starter is gone is listed by
# `heavy status` and ended by the next entry past the heavy wall time, while one whose starter lives is only listed
defmodule LagrangeHost.LoopHostLaneGateStrayTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stubs of loop_host_lane_gate_test.exs, and a fixture VM: the entry reads `/proc` from LANE_GATE_PROC_ROOT, a stub
  # `ps` answers for the fixture's pid from its directory there (`ppid`, `etimes`) and passes any other pid to the real
  # `ps`, and a stub `kill` records its arguments in STUB_LOG.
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
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-16}"
|,
    "ps" => ~S"""
    #!/bin/sh
    args="$*"
    pid=""
    fields=""
    while [ $# -gt 0 ]; do
      case "$1" in
        -p) pid="$2"; shift ;;
        -o) fields="$fields ${2%=}"; shift ;;
      esac
      shift
    done
    if [ -n "$pid" ] && [ -r "$LANE_GATE_PROC_ROOT/$pid/stub-ppid" ]; then
      for f in $fields; do
        case "$f" in
          ppid) cat "$LANE_GATE_PROC_ROOT/$pid/stub-ppid" ;;
          etimes) cat "$LANE_GATE_PROC_ROOT/$pid/stub-etimes" ;;
          comm) echo beam.smp ;;
        esac
      done
      exit 0
    fi
    for p in /bin/ps /usr/bin/ps; do [ -x "$p" ] && exec "$p" $args; done
    exit 1
    """,
    "kill" => ~S"""
    #!/bin/sh
    echo "kill $*" >> "$STUB_LOG"
    exit 0
    """,
    "systemd-run" => ~S|#!/bin/bash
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
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
exit 0
|
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  @vm 3_999_999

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
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => @owner
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp kills(dir), do: Enum.filter(log_lines(dir), &String.starts_with?(&1, "kill "))

  defp timeless_settings(dir) do
    kept =
      Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(&(&1 =~ ~r/^LANE_GATE_(MAX_S_[A-Z]+|ORPHAN_S)=/))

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
        {"LANE_GATE_MAX_S_HEAVY", "2"},
        {"LANE_GATE_PROC_ROOT", Path.join(dir, "proc")},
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

  # The fixture `mix precommit` VM of the account in a login session's scope, 3 s old, its parent `parent`, its working
  # directory `manual/route-loop-checks`, 150 ticks of CPU.
  defp vm(dir, parent) do
    root = Path.join([dir, "proc", Integer.to_string(@vm)])
    cwd = Path.join(dir, "manual/route-loop-checks")
    File.mkdir_p!(root)
    File.mkdir_p!(cwd)
    File.write!(Path.join(root, "comm"), "beam.smp\n")

    File.write!(
      Path.join(root, "cmdline"),
      Enum.join(
        ~w(/usr/lib/erlang/erts/bin/beam.smp -- -root /usr/lib/erlang -extra /usr/bin/mix precommit),
        <<0>>
      ) <> <<0>>
    )

    File.write!(Path.join(root, "cgroup"), "0::/user.slice/user-1001.slice/session-750.scope\n")
    File.ln_s!(cwd, Path.join(root, "cwd"))

    File.write!(
      Path.join(root, "stat"),
      "#{@vm} (beam.smp) S #{parent} " <> String.duplicate("0 ", 9) <> "100 50 0 0\n"
    )

    File.write!(Path.join(root, "stub-ppid"), "#{parent}\n")
    File.write!(Path.join(root, "stub-etimes"), "3\n")
    cwd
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
    %{tmp_dir: dir}
  end

  describe "deployment/FR-535/S1" do
    @describetag scenario: "deployment/FR-535/S1"

    test "an old stray is listed by heavy status and ended by the next entry with TERM", %{
      tmp_dir: dir
    } do
      cwd = vm(dir, 1)

      {status, 0} = entry(dir, "/dev/null", ["heavy", "status"])
      assert status =~ "lane-gate: stray VM #{@vm} in #{cwd}, 3 s old, cpu 50%", status
      assert kills(dir) == [], status

      {out, 0} = entry(dir, lane_bundle(dir), [])
      assert kills(dir) == ["kill -s TERM #{@vm}"], out
      log = File.read!(Path.join(logs(dir), "lane-gate-demo.log"))
      assert log =~ "lane-gate: ended stray VM #{@vm} in #{cwd}, 3 s old", log
    end
  end

  describe "deployment/FR-535/S1, a pid that exits during the scan" do
    @describetag scenario: "deployment/FR-535/S1"

    test "a beam.smp pid dir without cmdline is skipped and the scan exits 0", %{tmp_dir: dir} do
      cwd = vm(dir, 1)
      gone = Path.join([dir, "proc", "3999998"])
      File.mkdir_p!(gone)
      File.write!(Path.join(gone, "comm"), "beam.smp\n")

      {status, 0} = entry(dir, "/dev/null", ["heavy", "status"])
      assert status =~ "lane-gate: stray VM #{@vm} in #{cwd}, 3 s old, cpu 50%", status
      refute status =~ "3999998", status
      refute status =~ "No such file", status

      {out, 0} = entry(dir, lane_bundle(dir), [])
      assert kills(dir) == ["kill -s TERM #{@vm}"], out
    end
  end

  describe "deployment/FR-535/S2" do
    @describetag scenario: "deployment/FR-535/S2"

    test "a VM whose starter lives is left alone and listed with its starter", %{tmp_dir: dir} do
      port = Port.open({:spawn_executable, "/bin/sleep"}, args: ["600"])
      {:os_pid, starter} = Port.info(port, :os_pid)

      on_exit(fn ->
        System.cmd("kill", ["-9", Integer.to_string(starter)], stderr_to_stdout: true)
      end)

      cwd = vm(dir, starter)

      {_out, 0} = entry(dir, lane_bundle(dir), [])
      assert kills(dir) == []

      {status, 0} = entry(dir, "/dev/null", ["heavy", "status"])

      assert status =~
               "lane-gate: VM #{@vm} outside every unit in #{cwd}, 3 s old, cpu 50%, started by #{starter}",
             status
    end
  end
end
