# protects: deployment/FR-449/S1 to S3, `lagrange-lane-gate REPO` refuses a precommit with 75 while a heavy run
# of the account's queues is aged and another seat is held, runs it with no seat held, and compares a heavy
# claim's load with its ceiling by the five-minute figure; a landing check (`--class land`) never yields to an aged run
defmodule LagrangeHost.LoopHostLaneGateAgedTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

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
    echo "mix $* in $(pwd)" >> "$STUB_LOG"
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
echo "systemd-run unit=$unit in $(pwd)" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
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
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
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
  defp state(dir), do: Path.join(home(dir), ".local/state")
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp lock(dir, n), do: Path.join(logs(dir), "lane-gate-demo-#{n}.lock")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp started?(dir), do: Enum.any?(log_lines(dir), &(&1 =~ ~r/^(systemd-run|mix) /))

  defp entry(dir, bundle, args \\ []) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle | args
      ],
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"XDG_STATE_HOME", state(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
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

  # Seat `n` held by this test's BEAM, a live process.
  defp hold(dir, n) do
    File.mkdir_p!(lock(dir, n))
    File.write!(Path.join(lock(dir, n), "pid"), System.pid() <> "\n")
    File.write!(Path.join(lock(dir, n), "holder"), "tree aaaa from lane-one\n")
  end

  # Heavy run `id` aged, kept back `waited` s, as the queue publishes it, refreshed `ago` s back.
  defp publish(dir, id, waited, ago) do
    queue = Path.join(state(dir), "gatehouse/queue-47047")
    File.mkdir_p!(queue)
    now = System.os_time(:second)

    File.write!(
      Path.join(queue, "aged.json"),
      JSON.encode!(%{"id" => id, "load_wait_since" => now - waited, "refreshed" => now - ago})
    )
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
    %{tmp_dir: dir}
  end

  describe "deployment/FR-449/S1" do
    @describetag scenario: "deployment/FR-449/S1"

    test "a precommit yields to an aged run while a seat is held", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      hold(dir, 1)
      publish(dir, "r7", 1000, 5)

      {out, 75} = entry(dir, bundle)

      assert out =~
               ~r/lagrange-lane-gate: heavy run r7 has waited 100\d s on the load; new precommits wait/,
             out

      refute started?(dir), out
      refute File.exists?(lock(dir, 2))
    end

    test "a landing's precommit does not yield to an aged run", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      hold(dir, 1)
      publish(dir, "r7", 1000, 5)

      {out, 0} = entry(dir, bundle, ["precommit", "--class", "land"])
      assert out =~ "lane-gate: seat 2 of demo runs tree", out
    end

    test "a publication refreshed over 60 s ago holds nothing", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      hold(dir, 1)
      publish(dir, "r7", 1000, 90)

      {out, 0} = entry(dir, bundle)
      assert out =~ "lane-gate: seat 2 of demo runs tree", out
    end
  end

  describe "deployment/FR-449/S2" do
    @describetag scenario: "deployment/FR-449/S2"

    test "with no seat held the precommit runs", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      publish(dir, "r7", 1000, 5)

      {out, 0} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 1 of demo runs tree", out
      assert Enum.any?(log_lines(dir), &(&1 =~ "mix precommit")), out
    end
  end

  describe "deployment/FR-449/S3" do
    @describetag scenario: "deployment/FR-449/S3"

    test "a heavy claim reads the five-minute load", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      File.write!(Path.join(dir, "loadavg"), "26.10 22.40 21.00 3/900 1234\n")

      {out, 0} = entry(dir, bundle, ["prepush", "--grant=loop-train"])

      assert out =~ "lane-gate: seat 1 of demo runs tree", out
      assert Enum.any?(log_lines(dir), &(&1 =~ "mix gatehouse.heavy -- mix prepush")), out
    end
  end
end
