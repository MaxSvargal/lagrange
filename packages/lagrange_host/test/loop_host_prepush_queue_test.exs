# protects: with a heavy-run queue set, `lagrange-prepush REPO BRANCH SHA` enqueues the run and prints its queue id instead of refusing on busy seats, an admitted run without a prepush seat gives its heavy seat back, starts when a prepush seat frees, runs in prepush.slice through the gate wrapper so a green run records its pass, and writes a green verdict row, holding only the queue's heavy seat, whose token reaches the gate in the unit (deployment/FR-361/S1), and a red run records no pass and writes a red verdict row naming the failed step (deployment/FR-361/S2)
# protects: with every prepush seat busy a start enqueues into the real heavy-run queue and prints `queued <id>` (deployment/FR-386/S1), `--wait <id>` on a queued run returns its exit code and log tail (deployment/FR-386/S2), a start of a descendant sha supersedes the queued run of its branch with exit 130 (deployment/FR-386/S3), and a queued run of main or of a sibling sha is left alone (deployment/FR-386/S4), and a start with the host heavy seats full and the prepush seats free is queued and listed (deployment/FR-422/S2)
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
  enqueue) shift; while [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done; shift; mkdir -p "$STUB_Q"; printf '%s\n' "$@" > "$STUB_Q/q1.cmd"; echo "enqueue $*" >> "$STUB_LOG"; echo "enqueue seats=${GATEHOUSE_HEAVY_RUNS:-unset}" >> "$STUB_LOG"; echo q1 ;;
  wait) exit 0 ;;
esac
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
echo "mix seat=${GATEHOUSE_HEAVY_RUN:-none} seats=${GATEHOUSE_HEAVY_RUNS:-unset}" >> "$STUB_LOG"
if [ "$1 $2" = "gatehouse.run prepush" ]; then
  if [ -e "$STUB_MIX_FAIL.host" ]; then exit 75; fi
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
    # The rehearsal ends on the third look since the test held the seats.
    n=$(cat "$STUB_ACTIVE.n" 2>/dev/null); n=$(( ${n:-0} + 1 )); echo $n > "$STUB_ACTIVE.n"
    [ $n -ge 3 ] && : > "$STUB_ACTIVE"
    [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) [ "$4" = "$(cat "$STUB_ACTIVE.live" 2>/dev/null)" ] ;;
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
      {"GATEHOUSE_HEAVY_NO_ROOM", nil},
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
  defp admit(dir, extra \\ []) do
    [cmd | args] =
      dir |> Path.join("queue/q1.cmd") |> File.read!() |> String.split("\n", trim: true)

    System.cmd(cmd, args,
      stderr_to_stdout: true,
      env: [{"GATEHOUSE_HEAVY_RUN", "queue-seat-token"} | env(dir)] ++ extra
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
    File.write!(Path.join(dir, "active.n"), "0\n")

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
      assert out =~ "queued q1", out

      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run")),
             "it started before a seat was free"

      hold_both_seats(dir)
      no_room = Path.join(dir, "no-room")
      {given_back, 75} = admit(dir, [{"GATEHOUSE_HEAVY_NO_ROOM", no_room}])

      assert File.read!(no_room) ==
               "all 2 prepush seats are busy: lagrange-prepush-deadbeef lagrange-prepush-feedface\n",
             given_back

      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run")), given_back

      File.write!(Path.join(dir, "active"), "")
      File.rm!(no_room)
      {done, 0} = admit(dir, [{"GATEHOUSE_HEAVY_NO_ROOM", no_room}])
      refute File.exists?(no_room)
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

    test "a run whose queue names no file for the reason waits for the seat itself",
         %{tmp_dir: dir, sha: sha} do
      hold_both_seats(dir)
      {_, 0} = helper(dir, ["other", "develop", sha])
      hold_both_seats(dir)
      {done, 0} = admit(dir)
      assert done =~ "passed", done
    end

    test "a ticket admitted beside the live run of its commit gives its seat back and leaves that run's files",
         %{tmp_dir: dir, sha: sha, short: short} do
      {_, 0} = helper(dir, ["other", "develop", sha])
      File.write!(Path.join(dir, "active.live"), "lagrange-prepush-#{short}")
      run = Path.join(logs(dir), "prepush-#{short}.run")
      File.write!(run, "prepush #{sha} live\n")
      no_room = Path.join(dir, "no-room")

      {out, 75} = admit(dir, [{"GATEHOUSE_HEAVY_NO_ROOM", no_room}])

      assert File.read!(no_room) =~ "lagrange-prepush-#{short} of the same commit still runs", out
      assert File.read!(run) == "prepush #{sha} live\n"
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

  describe "the check of main" do
    setup %{tmp_dir: dir, sha: sha} do
      git(~w(push -q . #{sha}:refs/heads/main), cd: Path.join(dir, "srv/git/other.git"))
      :ok
    end

    test "runs in check.slice through the wrapper though its ticket says local only",
         %{tmp_dir: dir, sha: sha, short: short} do
      {_, 0} = helper(dir, ["other", "main", sha])
      conf = Path.join(home(dir), ".config/lagrange/prepush-other.env")
      File.write!(conf, File.read!(conf) <> "\nPREPUSH_QUEUE=\n")
      {done, 0} = admit(dir, [{"GATEHOUSE_LOCAL_ONLY", "1"}])

      lines = log_lines(dir)
      assert Enum.any?(lines, &(&1 =~ ~r/unit=lagrange-prepush-#{short} .* slice=check\.slice$/))
      assert "recorded pass for #{sha}" in lines, done
    end

    test "a run the host stops runs once more and is lost, not red",
         %{tmp_dir: dir, sha: sha, short: short} do
      File.write!(Path.join(dir, "mix_fails.host"), "")
      {_, 0} = helper(dir, ["other", "main", sha])
      {done, 75} = admit(dir)

      runs = Enum.count(log_lines(dir), &(&1 =~ ~r/^mix gatehouse\.run prepush/))
      assert runs == 2, done
      assert %{"status" => "lost", "failed" => []} = verdict(dir, short)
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

defmodule LagrangeHost.LoopHostPrepushHeavyQueueTest do
  # The rendered helper against the real heavy-run queue: `mix gatehouse.heavy` is this build's
  # `Mix.Tasks.Gatehouse.Heavy` run through `elixir`, on ports and a state directory of the test's own,
  # with one heavy seat; every other `mix` call is a stub. Tests of one module run one after another.
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  defp bins do
    code_path = Enum.map_join(:code.get_path(), " ", &"-pa #{&1}")

    %{
      "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
      "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
      "mix" =>
        ~S|#!/bin/sh
if [ "$1" = gatehouse.heavy ]; then
  shift
  [ "$1" = wait ] && echo "wait $2" >> "$STUB_EVENTS"
  exec elixir CODE_PATH -e 'Application.ensure_all_started(:mix); Gatehouse.Config.put_override(:root, System.get_env("STUB_GH_ROOT")); Mix.Tasks.Gatehouse.Heavy.run(System.argv())' "$@"
fi
echo "mix $* in $(pwd)" >> "$STUB_LOG"
if [ "$1 $2" = "gatehouse.run prepush" ]; then
  head=$(git rev-parse HEAD)
  if [ "$head" = "$(cat "$STUB_MIX_FAIL" 2>/dev/null)" ]; then echo "** (exit) the prepush of $head failed"; exit 3; fi
  echo "recorded pass for $head" >> "$STUB_LOG"
fi
|
        |> String.replace("CODE_PATH", code_path),
      # The queue runs its command under `mise exec --` where a host has mise, whose tools would hide the stubs.
      "mise" => ~S|#!/bin/sh
shift 2
exec "$@"
|,
      "systemd-run" => ~S|#!/bin/sh
# The queue's own runner falls back to a detached process; a prepush unit runs in the foreground with the
# user manager's environment, not the caller's: no heavy-run variable passes unless set.
case "$*" in *--unit=gatehouse-heavy-*) exit 1 ;; esac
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
# A run the queue admitted reports each look at the prepush seats to the test: `busy` or `free`.
case "$2" in
  list-units)
    if [ -n "${GATEHOUSE_HEAVY_RUN:-}" ]; then if [ -s "$STUB_ACTIVE" ]; then echo busy; else echo free; fi >> "$STUB_EVENTS"; fi
    [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) exit 1 ;;
esac
|
    }
  end

  @rows [
    %{"name" => "demo", "branch" => "develop", "prepush" => true},
    %{"name" => "other", "branch" => "develop", "prepush" => true}
  ]

  # `other`'s mirror: develop's first commit F; main m1 and its child m2; on lane, cut from m2 so a run proves its
  # commit unmerged (deployment/FR-416), a base B, l1 and its child l2 on `lane`, and l3, l1's sibling, on
  # `lane-sibling`.
  defp seed_other(dir) do
    mirror = Path.join(dir, "srv/git/other.git")
    work = Path.join(dir, "work-other")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add .), cd: work)
    git(~w(commit -m first), cd: work)
    commit = fn message -> git(~w(commit -q --allow-empty -m #{message}), cd: work) end
    head = fn -> git(~w(rev-parse HEAD), cd: work) end

    git(~w(checkout -q -b main develop), cd: work)
    commit.("m1")
    m1 = head.()
    commit.("m2")
    m2 = head.()
    git(~w(checkout -q -b lane main), cd: work)
    commit.("base")
    commit.("l1")
    l1 = head.()
    git(~w(checkout -q -b lane-sibling HEAD~1), cd: work)
    commit.("l3")
    l3 = head.()
    git(~w(checkout -q lane), cd: work)
    commit.("l2")
    l2 = head.()
    git(~w(push -q #{mirror} develop main lane lane-sibling), cd: work)
    %{f: git(~w(rev-parse develop), cd: work), m1: m1, m2: m2, l1: l1, l2: l2, l3: l3}
  end

  defp converge(dir) do
    bin = write_bins(dir, bins())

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
        "lagrange_loop_prepush_queue" => "mix gatehouse.heavy",
        "lagrange_loop_heavy_runs" => 1,
        "lagrange_loop_repos" => @rows,
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      shas = seed_other(dir)
      {out, 0} = converge(dir)
      %{converge_out: out, shas: shas}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    root = Path.join(dir, "gatehouse-root")
    File.mkdir_p!(root)
    {_, 0} = System.cmd("git", ~w(init -b main -q), cd: root)
    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1\n")
    File.write!(Path.join(root, ".gatehouse.exs"), "[heavy_run: [docker_free_floor: 0]]\n")
    # The queue lock is 31 below the first seat; the block holds both.
    port = free_block(40) + 33
    queue = Path.join(dir, "state/gatehouse/queue-#{port}")
    on_exit(fn -> System.cmd("pkill", ["-9", "-f", dir], stderr_to_stdout: true) end)
    %{tmp_dir: dir, port: port, queue: queue, root: root, events: follow_events(dir)}
  end

  # The stubs' events reach the test as messages: `busy` or `free` from an admitted run's look at the seats,
  # `wait ID` from a wait on the queue.
  defp follow_events(dir) do
    path = Path.join(dir, "events")
    File.write!(path, "")

    Port.open({:spawn_executable, System.find_executable("tail")}, [
      :binary,
      {:line, 1_000},
      args: ["-n", "+1", "-f", path]
    ])
  end

  defp assert_event(%{events: events}, line),
    do: assert_receive({^events, {:data, {:eol, ^line}}}, 60_000)

  defp free_block(count) do
    first = 10_000 + :rand.uniform(20_000)
    taken = for port <- first..(first + count - 1), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1})
    for {:ok, socket} <- taken, do: :gen_tcp.close(socket)
    if Enum.all?(taken, &match?({:ok, _}, &1)), do: first, else: free_block(count)
  end

  defp env(%{tmp_dir: dir, port: port, root: root}) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_ACTIVE", Path.join(dir, "active")},
      {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
      {"STUB_GH_ROOT", root},
      {"STUB_EVENTS", Path.join(dir, "events")},
      {"XDG_STATE_HOME", Path.join(dir, "state")},
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HEAVY_NO_ROOM", nil},
      {"GATEHOUSE_HEAVY_RUNS", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      {"GATEHOUSE_HEAVY_WAIT_MS", nil},
      {"LAGRANGE_PREPUSH_POLL", "0.1"},
      {"LAGRANGE_PREPUSH_LOADAVG", Path.join(dir, "no-such-loadavg")},
      {"GATEHOUSE_LOADAVG", Path.join(dir, "loadavg")},
      # The host the tests run on may be under pressure: an empty `/proc` holds nothing.
      {"GATEHOUSE_PROC", Path.join(dir, "no-such-proc")},
      {"GATEHOUSE_ROOM", Path.join(dir, "room")},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp helper(context, args),
    do:
      System.cmd(Path.join(context.tmp_dir, "bin/lagrange-prepush"), args,
        stderr_to_stdout: true,
        env: env(context)
      )

  defp start(context, branch, sha) do
    {out, 0} = helper(context, ["other", branch, sha])
    [_, id] = Regex.run(~r/^queued (\S+)$/m, out)
    id
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  defp hold_both_seats(dir),
    do:
      File.write!(
        Path.join(dir, "active"),
        "lagrange-prepush-deadbeef\nlagrange-prepush-feedface\n"
      )

  defp free_seats(dir), do: File.write!(Path.join(dir, "active"), "")

  defp ticket(context, id),
    do: context.queue |> Path.join("#{id}.json") |> File.read!() |> JSON.decode!()

  defp state(context, id), do: ticket(context, id)["state"]

  defp log(dir), do: File.read!(Path.join(dir, "log"))
  defp short(sha), do: String.slice(sha, 0, 8)

  defp hold_heavy_seat(context), do: until(fn -> take_port(context.port) end)

  defp take_port(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}) do
      {:ok, socket} -> socket
      {:error, :eaddrinuse} -> nil
    end
  end

  defp until(check, tries \\ 600) do
    cond do
      value = check.() ->
        value

      tries == 0 ->
        flunk("it never came")

      true ->
        Process.sleep(100)
        until(check, tries - 1)
    end
  end

  describe "deployment/FR-386/S1" do
    @describetag scenario: "deployment/FR-386/S1"

    test "a start with both seats busy is queued with its id and runs only once a seat frees",
         %{shas: shas} = context do
      hold_both_seats(context.tmp_dir)

      {out, 0} = helper(context, ["other", "lane", shas.l1])
      assert [_, id] = Regex.run(~r/^queued (\S+)$/m, out), out
      refute out =~ "all 2 seats", out
      assert %{"branch" => "lane", "sha" => sha} = ticket(context, id)
      assert sha == shas.l1

      # Admitted to the heavy seat, the run found both prepush seats busy and gave it back; asked again, it did so again.
      assert_event(context, "busy")
      until(fn -> (ticket(context, id)["waiting"] || "") =~ "all 2 prepush seats are busy" end)
      assert_event(context, "busy")
      seat = hold_heavy_seat(context)
      until(fn -> state(context, id) == "queued" end)
      :gen_tcp.close(seat)

      refute log(context.tmp_dir) =~ "unit=lagrange-prepush-#{short(shas.l1)}",
             log(context.tmp_dir)

      free_seats(context.tmp_dir)
      {done, 0} = helper(context, ["--wait", id])
      assert done =~ "prepush #{short(shas.l1)} passed", done

      assert log(context.tmp_dir) =~
               ~r/^systemd-run unit=lagrange-prepush-#{short(shas.l1)} .* slice=prepush\.slice$/m

      assert log(context.tmp_dir) =~ "recorded pass for #{shas.l1}"
    end
  end

  describe "deployment/FR-386/S2" do
    @describetag scenario: "deployment/FR-386/S2"

    test "wait on a queued id returns when the run ends, with its exit code and log tail",
         %{shas: shas} = context do
      File.write!(Path.join(context.tmp_dir, "mix_fails"), shas.l1)
      seat = hold_heavy_seat(context)
      id = start(context, "lane", shas.l1)
      assert state(context, id) == "queued"

      waiter = Task.async(fn -> helper(context, ["--wait", id]) end)
      assert_event(context, "wait #{id}")
      assert state(context, id) == "queued", "the run was admitted before the wait began"

      :gen_tcp.close(seat)
      {out, code} = Task.await(waiter, 120_000)
      assert code == 3, out
      assert out =~ "prepush #{short(shas.l1)} failed with 3", out
      assert out =~ "the prepush of #{shas.l1} failed", out
    end
  end

  describe "deployment/FR-386/S3" do
    @describetag scenario: "deployment/FR-386/S3"

    test "a start of a descendant sha supersedes the queued run of its branch",
         %{shas: shas} = context do
      hold_heavy_seat(context)
      older = start(context, "lane", shas.l1)
      newer = start(context, "lane", shas.l2)

      assert state(context, older) == "superseded"
      {out, 130} = helper(context, ["--wait", older])
      assert out =~ "superseded by #{short(shas.l2)}", out
      assert state(context, newer) == "queued"
    end
  end

  describe "deployment/FR-386/S4" do
    @describetag scenario: "deployment/FR-386/S4"

    test "a descendant of main and a sibling sha of lane leave the queued runs alone",
         %{shas: shas} = context do
      hold_heavy_seat(context)
      main = start(context, "main", shas.m1)
      lane = start(context, "lane", shas.l1)
      start(context, "main", shas.m2)
      # A sibling start is refused while the run of its branch is queued (deployment/FR-393/S5).
      {out, 2} = helper(context, ["other", "lane", shas.l3])
      assert out =~ "queue id #{lane}", out

      assert state(context, main) == "queued"
      assert state(context, lane) == "queued"
    end
  end

  describe "deployment/FR-422/S2" do
    @describetag scenario: "deployment/FR-422/S2"

    test "with the host's heavy seat held and the prepush seats free a start is queued and listed",
         %{shas: shas} = context do
      seat = hold_heavy_seat(context)
      free_seats(context.tmp_dir)

      {out, 0} = helper(context, ["other", "lane", shas.l1])
      assert [_, id] = Regex.run(~r/^queued (\S+)$/m, out), out
      assert state(context, id) == "queued"

      {status, 0} =
        System.cmd(Path.join(context.tmp_dir, "bin/mix"), ["gatehouse.heavy", "status"],
          stderr_to_stdout: true,
          env: env(context)
        )

      assert status =~ id, status
      refute log(context.tmp_dir) =~ "unit=lagrange-prepush-#{short(shas.l1)}"
      :gen_tcp.close(seat)
    end
  end
end
