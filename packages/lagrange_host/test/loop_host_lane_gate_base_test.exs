# protects: deployment/FR-471/S1, `lagrange-lane-gate REPO` sets the seat clone's branches to the mirror's before
# the gate runs and again when a prepush that waited in the heavy queue finds main moved, so a prepush judges
# against the base the mirror holds now
defmodule LagrangeHost.LoopHostLaneGateBaseTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000
  @moduletag scenario: "deployment/FR-471/S1"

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
    if [ "$1 $2 $3 $4" = "gatehouse.heavy -- mix prepush" ] && [ -n "$STUB_MAIN_MOVES" ]; then
      sh "$STUB_MAIN_MOVES" && sh -c "$GATEHOUSE_BASE_REFRESH"
    fi
    echo "mix $* with develop at $(git rev-parse refs/heads/develop)" >> "$STUB_LOG"
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo 16
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
exit 0
|
  }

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
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp entry(dir, bundle, env \\ []) do
    home = Path.join([dir, "homes", "dev1"])

    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo prepush --grant=loop-train < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle
      ],
      stderr_to_stdout: true,
      env: [
        {"HOME", home},
        {"XDG_STATE_HOME", Path.join(home, ".local/state")},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        | env
      ]
    )
  end

  defp lane_bundle(dir, mirror) do
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{mirror} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), cd: lane)
    git(~w(commit -q -m lane), cd: lane)
    bundle = Path.join(dir, "tree.bundle")
    git(["bundle", "create", bundle, "HEAD~1..develop"], cd: lane)
    bundle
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

  test "a seat made at A runs with the mirror's develop at B", %{tmp_dir: dir} do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.write!(Path.join(work, "b.txt"), "b\n")
    git(~w(add b.txt), cd: work)
    git(~w(commit -q -m b), cd: work)
    git(~w(push -q #{mirror} develop), cd: work)
    b = git(~w(rev-parse develop), cd: mirror)

    {out, 0} = entry(dir, lane_bundle(dir, mirror))

    assert out =~ "lane-gate: seat 1 of demo runs tree", out
    assert File.read!(Path.join(dir, "log")) =~ "with develop at #{b}", out
  end

  test "a prepush whose develop moved while it waited in the heavy queue runs on the mirror's new develop",
       %{tmp_dir: dir} do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    bundle = lane_bundle(dir, mirror)
    before = git(~w(rev-parse develop), cd: mirror)
    moves = Path.join(dir, "main-moves.sh")

    File.write!(moves, """
    cd #{work} && echo c > c.txt && git add c.txt &&
      git -c user.name=t -c user.email=t@example.com commit -q -m c && git push -q #{mirror} develop
    """)

    {out, 0} = entry(dir, bundle, [{"STUB_MAIN_MOVES", moves}])

    moved = git(~w(rev-parse develop), cd: mirror)
    assert moved != before, out

    assert File.read!(Path.join(dir, "log")) =~
             "mix gatehouse.heavy -- mix prepush with develop at #{moved}",
           out
  end
end
