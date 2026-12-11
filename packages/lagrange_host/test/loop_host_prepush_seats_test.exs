# protects: `lagrange-prepush` bounds its gate VM by the run's share of the host's core budget: it passes the budget and the weight and the flags `mix gatehouse.vm_flags` prints as `ERL_AFLAGS` (testing/FR-1478/S1)
defmodule LagrangeHost.LoopHostPrepushSeatsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @bins %{
    "getent" => ~S"""
    #!/bin/sh
    echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
    """,
    "lagrange-as" => ~S"""
    #!/bin/sh
    while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
    shift
    exec "$@"
    """,
    "mix" => ~S"""
    #!/bin/sh
    if [ "$1" = gatehouse.vm_flags ]; then
      seats=${GATEHOUSE_HEAVY_RUNS:-1}
      [ -z "$GATEHOUSE_BUDGET_CORES" ] || seats=$((GATEHOUSE_BUDGET_CORES / ${GATEHOUSE_RUN_WEIGHT:-1}))
      n=$((32 / seats))
      echo "+S $n:$n +sbwt none"
      exit 0
    fi
    echo "mix $* aflags=$ERL_AFLAGS budget=$GATEHOUSE_BUDGET_CORES weight=$GATEHOUSE_RUN_WEIGHT" >> "$STUB_LOG"
    """,
    "systemd-run" => ~S"""
    #!/bin/sh
    while [ "${1#--}" != "$1" ]; do
      case "$1" in
        --working-directory=*) cd "${1#--working-directory=}" ;;
        --setenv=*) export "${1#--setenv=}" ;;
      esac
      shift
    done
    exec "$@"
    """,
    "systemctl" => ~S"""
    #!/bin/sh
    case "$2" in is-active) exit 1 ;; *) exit 0 ;; esac
    """
  }

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  defp converge(dir, budget) do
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
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_loop_heavy_runs" => 3,
        "lagrange_loop_lane_gate_budget" => budget
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp prepush_gate(dir) do
    helper =
      System.cmd(Path.join(dir, "bin/lagrange-prepush"), ["develop"],
        stderr_to_stdout: true,
        env: [
          {"HOME", Path.join([dir, "homes", "dev1"])},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"STUB_HOMES", Path.join(dir, "homes")},
          {"STUB_LOG", Path.join(dir, "log")},
          {"LAGRANGE_PREPUSH_POLL", "0.1"},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ]
      )

    assert {_out, 0} = helper
    lines = dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)
    Enum.find(lines, &String.starts_with?(&1, "mix prepush"))
  end

  defp start(dir, budget) do
    seed_mirror(dir)
    {_, 0} = converge(dir, budget)
    prepush_gate(dir)
  end

  @tag scenario: "testing/FR-1478/S1"
  test "a heavy prepush's gate VM carries its share of the budget", %{tmp_dir: dir} do
    gate = start(dir, %{"cores" => 40, "heavy_weight" => 13, "light_weight" => 4})

    assert gate =~ "aflags=+S 10:10 ", gate
    assert gate =~ "budget=40 weight=13", gate
  end

  @tag scenario: "testing/FR-1478/S1"
  test "a host without a budget passes none and takes the heavy seats", %{tmp_dir: dir} do
    gate = start(dir, %{"cores" => "", "heavy_weight" => 13, "light_weight" => 4})

    assert gate =~ "aflags=+S 10:10 ", gate
    assert gate =~ "budget= weight=", gate
  end
end
