defmodule LagrangeHost.LoopHostPrepushCase do
  @moduledoc """
  The converge of the prepush tests, with its stub bins, the account and clone
  paths and the readers of the helper's logs, that the `loop_host_prepush_*`
  modules share.
  """

  import LagrangeHost.LoopHostCase

  @bins %{
    "fakeq" => ~S|#!/bin/sh
# A fake heavy-run queue: enqueue stores the command for the test to admit.
case "$1" in
  enqueue) shift; while [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done; shift; mkdir -p "$STUB_Q"; printf '%s\n' "$@" > "$STUB_Q/q1.cmd"; echo q1 ;;
  wait) exit 0 ;;
esac
|,
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd) at $(git rev-parse HEAD 2>/dev/null) docker=$DOCKER_HOST keep=$GATEHOUSE_KEEP_GOING mirrors=$LAGRANGE_CANARY_MIRRORS heavy=$GATEHOUSE_HEAVY_RUNS" >> "$STUB_LOG"
if [ -n "$GATEHOUSE_BASE_REFRESH" ]; then echo "refresh-env $GATEHOUSE_BASE_REFRESH" >> "$STUB_LOG"; fi
if [ -n "${LAGRANGE_CANARY_PRODUCTS+x}" ]; then echo "canary-products $LAGRANGE_CANARY_PRODUCTS" >> "$STUB_LOG"; fi
if [ -n "$GATEHOUSE_VM_CEILING" ]; then echo "vm-ceiling $GATEHOUSE_VM_CEILING" >> "$STUB_LOG"; fi
if [ "$1" = lagrange.loop ] && [ -n "$STUB_REHEARSAL" ]; then echo derived > rehearsal.txt; fi
gate=""
case "$1" in prepush) gate=1 ;; gatehouse.run) gate=1 ;; esac
if [ -n "$gate" ] && [ -n "$STUB_MAIN_MOVES" ]; then
  sh "$STUB_MAIN_MOVES" && sh -c "$GATEHOUSE_BASE_REFRESH"
  rc=$?; if [ "$rc" -ne 0 ]; then exit "$rc"; fi
fi
if [ -n "$gate" ]; then echo "base: main at $(git rev-parse -q --verify refs/heads/main)"; fi
if [ "$1" = prepush ] && [ -e "$STUB_MIX_FAIL" ]; then echo "** (Mix) gate refused: boom error"; echo "all fine here"; exit 1; fi
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --slice=*) slice=${1#--slice=} ;;
  esac
  shift
done
echo "systemd-run unit=$unit in $(pwd) slice=$slice" >> "$STUB_LOG"
[ -n "$STUB_SLOW" ] && sleep "$STUB_SLOW"
[ -n "$STUB_REGISTER" ] && echo "$unit" >> "$STUB_ACTIVE"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) [ -s "$STUB_ACTIVE" ] && grep -qx "$4" "$STUB_ACTIVE" ;;
  stop) [ -f "$STUB_ACTIVE" ] && { grep -vx "$3" "$STUB_ACTIVE" > "$STUB_ACTIVE.new"; mv "$STUB_ACTIVE.new" "$STUB_ACTIVE"; }; exit 0 ;;
esac
|
  }

  @owner %{"name" => "dev1"}

  def converge(dir, repos, vars \\ %{}) do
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
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => repos,
        "lagrange_loop_owner" => @owner
      }
      |> Map.merge(vars),
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")}
      ]
    )
  end

  def helper(dir, args, extra \\ []) do
    System.cmd(Path.join(dir, "bin/lagrange-prepush"), args,
      stderr_to_stdout: true,
      env:
        extra ++
          [
            {"HOME", home(dir)},
            {"GIT_CONFIG_GLOBAL", "/dev/null"},
            {"GIT_CONFIG_SYSTEM", "/dev/null"},
            {"STUB_HOMES", Path.join(dir, "homes")},
            {"STUB_LOG", Path.join(dir, "log")},
            {"STUB_ACTIVE", Path.join(dir, "active")},
            {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
            {"LAGRANGE_PREPUSH_POLL", "0.1"},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
    )
  end

  def home(dir), do: Path.join([dir, "homes", "dev1"])
  def settings(dir), do: Path.join(home(dir), ".config/lagrange/prepush.env")

  def clone(dir, seat \\ 1),
    do: Path.join(home(dir), if(seat == 1, do: "prepush/demo", else: "prepush/demo-#{seat}"))

  def logs(dir), do: Path.join(home(dir), "loops/logs")

  def log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  def ready(context) do
    %{tmp_dir: dir} = copy(context)
    mirror = Path.join(dir, "srv/git/demo.git")
    sha = git(~w(rev-parse develop), cd: mirror)
    %{tmp_dir: dir, mirror: mirror, sha: sha, short: String.slice(sha, 0, 8)}
  end

  def push_commit(dir, mirror, parent, branch) do
    work = Path.join(dir, "work")

    sha =
      git(
        ~w(commit-tree -m #{branch}-#{System.unique_integer([:positive])} #{parent}^{tree} -p #{parent}),
        cd: work
      )

    git(~w(push #{mirror} +#{sha}:refs/heads/#{branch}), cd: work)
    sha
  end
end
