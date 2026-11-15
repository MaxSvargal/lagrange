# protects: with a heavy-run queue set, `lagrange-prepush REPO BRANCH SHA` enqueues the run and prints its queue id instead of refusing on busy seats, the admitted run waits for a prepush seat, runs in prepush.slice through the gate wrapper so a green run records its pass, and writes a green verdict row, holding only the queue's heavy seat, whose token reaches the gate in the unit (deployment/FR-361/S1), and a red run records no pass and writes a red verdict row naming the failed step (deployment/FR-361/S2)
defmodule LagrangeHost.LoopHostPrepushQueueTest do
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
    "fakeq" => ~S|#!/bin/sh
# A fake heavy-run queue: enqueue stores the command for the test to admit, wait returns at once.
case "$1" in
  enqueue) shift; [ "$1" = -- ] && shift; mkdir -p "$STUB_Q"; printf '%s\n' "$@" > "$STUB_Q/q1.cmd"; echo "enqueue $*" >> "$STUB_LOG"; echo "enqueue seats=${GATEHOUSE_HEAVY_RUNS:-unset}" >> "$STUB_LOG"; echo q1 ;;
  wait) exit 0 ;;
esac
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
echo "mix seat=${GATEHOUSE_HEAVY_RUN:-none} seats=${GATEHOUSE_HEAVY_RUNS:-unset}" >> "$STUB_LOG"
if [ "$1 $2" = "gatehouse.run prepush" ]; then
  if [ -e "$STUB_MIX_FAIL" ]; then echo '{"name":"browser_tier","status":"failed","findings":[]}'; exit 1; fi
  echo "recorded pass for $(git rev-parse HEAD)" >> "$STUB_LOG"
fi
|,
    "systemd-run" => ~S|#!/bin/sh
# A transient unit gets the user manager's environment, not the caller's: no heavy-run variable passes unless set.
for kv in $(env); do case "$kv" in GATEHOUSE_*=*) unset "${kv%%=*}" ;; esac; done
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
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units)
    # The rehearsal ends on the third look: the admitted run polled twice while every seat was held.
    n=$(cat "$STUB_ACTIVE.n" 2>/dev/null); n=$(( ${n:-0} + 1 )); echo $n > "$STUB_ACTIVE.n"
    [ $n -ge 3 ] && : > "$STUB_ACTIVE"
    [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) exit 1 ;;
esac
|
  }

  @rows [
    %{"name" => "demo", "branch" => "develop", "prepush" => true},
    %{"name" => "other", "branch" => "develop", "prepush" => true}
  ]

  defp seed_other(dir) do
    mirror = Path.join(dir, "srv/git/other.git")
    work = Path.join(dir, "work-other")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add .), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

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
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_prepush_queue" => Path.join(bin, "fakeq"),
        "lagrange_loop_repos" => @rows,
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp env(dir) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_Q", Path.join(dir, "queue")},
      {"STUB_ACTIVE", Path.join(dir, "active")},
      {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
      {"LAGRANGE_PREPUSH_POLL", "0.1"},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp helper(dir, args),
    do:
      System.cmd(Path.join(dir, "bin/lagrange-prepush"), args,
        stderr_to_stdout: true,
        env: env(dir)
      )

  # What the queue does once a seat of its own is free: it runs the stored command with the seat's token,
  # as `Gatehouse.HeavyRun.Queue.Runner.execute/2` does.
  defp admit(dir) do
    [cmd | args] =
      dir |> Path.join("queue/q1.cmd") |> File.read!() |> String.split("\n", trim: true)

    System.cmd(cmd, args,
      stderr_to_stdout: true,
      env: [{"GATEHOUSE_HEAVY_RUN", "queue-seat-token"} | env(dir)]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp clone(dir, name), do: Path.join(home(dir), "prepush/#{name}")
  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      seed_other(dir)
      {out, 0} = converge(dir)
      %{converge_out: out}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    sha = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/other.git"))
    %{tmp_dir: dir, sha: sha, short: String.slice(sha, 0, 8)}
  end

  defp hold_both_seats(dir) do
    File.write!(
      Path.join(dir, "active"),
      "lagrange-prepush-deadbeef\nlagrange-prepush-feedface\n"
    )

    File.write!(Path.join(logs(dir), "prepush-deadbeef.seat"), "1\n")
    File.write!(Path.join(logs(dir), "prepush-feedface.seat"), "2\n")
  end

  defp verdict(dir, short),
    do: dir |> logs() |> Path.join("prepush-#{short}.verdict") |> File.read!() |> JSON.decode!()

  describe "deployment/FR-361/S1" do
    @describetag scenario: "deployment/FR-361/S1"

    test "a run beside a rehearsal is queued, starts when a seat frees, records its pass and a green row",
         %{tmp_dir: dir, sha: sha, short: short} do
      hold_both_seats(dir)

      {out, 0} = helper(dir, ["other", "develop", sha])
      assert out =~ "queue q1", out

      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run")),
             "it started before a seat was free"

      {done, 0} = admit(dir)
      polls = dir |> Path.join("active.n") |> File.read!() |> String.trim() |> String.to_integer()
      assert polls >= 3, "the admitted run did not wait for a seat"
      assert done =~ "passed", done

      lines = log_lines(dir)

      assert Enum.any?(
               lines,
               &(&1 =~
                   ~r/^systemd-run unit=lagrange-prepush-#{short} in #{Regex.escape(clone(dir, "other"))} slice=prepush\.slice$/)
             ),
             Enum.join(lines, "\n")

      assert "recorded pass for #{sha}" in lines

      refute Enum.any?(lines, &(&1 =~ ~r/^mix prepush /)),
             "the alias ran without the gate wrapper"

      row = verdict(dir, short)
      assert %{"gate" => "prepush", "status" => "ok", "commit" => ^sha, "repo" => "other"} = row
    end

    test "a queued run holds one heavy seat: the queue's, counted from the account's heavy runs",
         %{tmp_dir: dir, sha: sha} do
      {_, 0} = helper(dir, ["other", "develop", sha])
      {done, 0} = admit(dir)
      lines = log_lines(dir)

      assert "enqueue seats=2" in lines,
             "the queue counts its seats apart from the run's: " <> Enum.join(lines, "\n")

      assert "mix seat=queue-seat-token seats=2" in lines,
             "the gate inside the unit takes a second seat: " <> done <> Enum.join(lines, "\n")
    end
  end

  describe "deployment/FR-361/S2" do
    @describetag scenario: "deployment/FR-361/S2"

    test "a red run records no pass and its row names the failed step",
         %{tmp_dir: dir, sha: sha, short: short} do
      File.write!(Path.join(dir, "mix_fails"), "")

      {_, 0} = helper(dir, ["other", "develop", sha])
      {done, code} = admit(dir)

      assert code != 0, done
      refute Enum.any?(log_lines(dir), &(&1 =~ "recorded pass"))
      row = verdict(dir, short)
      assert %{"status" => "failed", "failed" => [%{"step" => "browser_tier"}]} = row
    end
  end
end
