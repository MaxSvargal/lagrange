# protects: testing/FR-1524/S2, `lagrange-lane-gate REPO GATE --commit=SHA` runs a commit the mirror holds with no
# bundle sent, and refuses one it does not hold
defmodule LagrangeHost.LoopHostLaneGateCommitTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000
  @moduletag scenario: "testing/FR-1524/S2"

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
    echo "mix $* at $(git rev-parse HEAD)" >> "$STUB_LOG"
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
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp entry(dir, sha) do
    home = Path.join([dir, "homes", "dev1"])

    System.cmd(
      "sh",
      [
        "-c",
        ~S|exec "$0" demo prepush "--commit=$1" < /dev/null|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        sha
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
      ]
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

  test "a commit the mirror holds runs by name", %{tmp_dir: dir} do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.write!(Path.join(work, "c.txt"), "c\n")
    git(~w(add c.txt), cd: work)
    git(~w(commit -q -m c), cd: work)
    git(~w(push -q #{mirror} develop), cd: work)
    sha = git(~w(rev-parse develop), cd: mirror)
    tree = git(["rev-parse", sha <> "^{tree}"], cd: mirror)

    {out, 0} = entry(dir, sha)

    assert out =~ "lane-gate: seat 1 of demo runs tree #{tree}", out
    assert File.read!(Path.join(dir, "log")) =~ "at #{sha}", out
  end

  test "a commit the mirror does not hold is refused", %{tmp_dir: dir} do
    {out, 2} = entry(dir, String.duplicate("ab", 20))

    assert out =~ "the mirror does not hold #{String.duplicate("ab", 20)}", out
    assert File.read!(Path.join(dir, "log")) == ""
  end
end
