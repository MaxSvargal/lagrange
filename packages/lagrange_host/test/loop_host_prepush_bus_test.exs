# protects: deployment/FR-256, `lagrange-prepush` run under sudo, which sets no XDG_RUNTIME_DIR, reaches the account's
# own user manager: it sets XDG_RUNTIME_DIR and DBUS_SESSION_BUS_ADDRESS from its uid when they are unset, and a start
# whose user manager is still unreachable fails closed with a line naming the bus and leaves no run files behind
defmodule LagrangeHost.LoopHostPrepushBusTest do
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
    echo "mix $*" >> "$STUB_LOG"
    """,
    "systemd-run" => ~S"""
    #!/bin/sh
    echo "bus XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-} DBUS_SESSION_BUS_ADDRESS=${DBUS_SESSION_BUS_ADDRESS:-}" >> "$STUB_LOG"
    if [ -e "$STUB_NO_BUS" ]; then
      echo "Failed to connect to bus: No medium found" >&2
      exit 1
    fi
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
    [ -e "$STUB_NO_BUS" ] && { echo "Failed to connect to bus: No medium found" >&2; exit 1; }
    case "$2" in is-active) exit 1 ;; *) exit 0 ;; esac
    """
  }

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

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
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  # The helper as `sudo -u` starts it: no XDG_RUNTIME_DIR and no DBUS_SESSION_BUS_ADDRESS.
  defp prepush(dir) do
    System.cmd(Path.join(dir, "bin/lagrange-prepush"), ["develop"],
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"XDG_RUNTIME_DIR", nil},
        {"DBUS_SESSION_BUS_ADDRESS", nil},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_NO_BUS", Path.join(dir, "no_bus")},
        {"LAGRANGE_PREPUSH_POLL", "0.1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp log(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp run_files(dir),
    do: Path.wildcard(Path.join(home(dir), "**/prepush-*.{seat,branch,repo,run,after,queue}"))

  setup %{tmp_dir: dir} do
    seed_mirror(dir)
    {_, 0} = converge(dir)
    File.write!(Path.join(dir, "log"), "")
    :ok
  end

  test "a start under sudo reaches its own user manager by its uid", %{tmp_dir: dir} do
    uid = "id" |> System.cmd(["-u"]) |> elem(0) |> String.trim()
    assert {out, 0} = prepush(dir)

    assert "bus XDG_RUNTIME_DIR=/run/user/#{uid} DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/#{uid}/bus" in log(
             dir
           ),
           out

    assert Enum.any?(log(dir), &String.starts_with?(&1, "mix prepush")), out
  end

  test "a start whose user manager is unreachable fails closed and leaves no run files", %{
    tmp_dir: dir
  } do
    File.write!(Path.join(dir, "no_bus"), "")
    assert {out, 2} = prepush(dir)

    assert out =~
             ~r/lagrange-prepush: the user manager of \S+ is unreachable over unix:path=\/run\/user\/\d+\/bus/,
           out

    assert out =~ "nothing is queued", out
    assert run_files(dir) == [], out
    refute Enum.any?(log(dir), &String.starts_with?(&1, "mix prepush")), out
  end
end
