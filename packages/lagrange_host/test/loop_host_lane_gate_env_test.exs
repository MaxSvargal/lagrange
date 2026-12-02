# protects: deployment/FR-458/S1, the converge writes a repository row's env into its lane-gate settings and
# `lagrange-lane-gate REPO` passes each of it to the run's unit, so the gate there picks the same database or
# toolchain as the loop checkout's runs; the heavy-queue answer `heavy seat` reads the same env, so its report names
# the heavy seats the host runs (deployment/FR-458, testing/FR-1347)
defmodule LagrangeHost.LoopHostLaneGateEnvTest do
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
    "mix" => ~S|#!/bin/sh
echo "mix $* pg=${RESHER_TEST_PG:-unset} runs=${GATEHOUSE_HEAVY_RUNS:-unset}" >> "$STUB_LOG"
exit 0
|,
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
        "lagrange_loop_repos" => [
          %{
            "name" => "demo",
            "branch" => "develop",
            "prepush" => true,
            "env" => %{"RESHER_TEST_PG" => "container", "GATEHOUSE_HEAVY_RUNS" => "3"}
          }
        ],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  defp bundle(dir) do
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{Path.join(dir, "srv/git/demo.git")} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    path = Path.join(dir, "tree.bundle")
    git(["bundle", "create", path, "#{base}..refs/lane-gate/t"], cd: lane)
    path
  end

  defp entry(dir, bundle) do
    System.cmd(
      "sh",
      ["-c", ~S|exec "$0" demo < "$1"|, Path.join(dir, "bin/lagrange-lane-gate"), bundle],
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_LOG", Path.join(dir, "log")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {out, 0} = converge(dir)
      %{first_converge: out}
    end)
  end

  setup context, do: copy(context)

  @tag scenario: "deployment/FR-458/S1"
  test "the settings carry the row's env and the gate unit has it", %{
    tmp_dir: dir,
    first_converge: first
  } do
    settings = File.read!(Path.join(home(dir), ".config/lagrange/lane-gate-demo.env"))
    assert settings =~ ~r/^RESHER_TEST_PG=container$/m, first

    File.write!(Path.join(dir, "log"), "")
    assert {out, 0} = entry(dir, bundle(dir))
    assert File.read!(Path.join(dir, "log")) =~ "mix precommit pg=container", out
  end

  # check-178 runs GATEHOUSE_HEAVY_RUNS=2 from its row, and its report said
  # "1 heavy seats" (dev1 gate logs of 2026-11-21).
  @tag scenario: "deployment/FR-458/S1"
  test "the heavy-queue answer runs with the row's env", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "log"), "")

    assert {out, 0} =
             System.cmd(Path.join(dir, "bin/lagrange-lane-gate"), ~w(demo heavy seat --json),
               stderr_to_stdout: true,
               env: [
                 {"HOME", home(dir)},
                 {"GATEHOUSE_HEAVY_RUNS", nil},
                 {"STUB_LOG", Path.join(dir, "log")},
                 {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
               ]
             )

    assert File.read!(Path.join(dir, "log")) =~
             "mix gatehouse.heavy seat --json pg=container runs=3",
           out
  end
end
