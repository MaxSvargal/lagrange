# protects: one prepush runs per repository and branch: a sibling start is refused unless --supersede cancels the live run, a start of a sha that is already queued or running attaches to it without touching its files, two repositories with a branch of one name do not collide, and the queue path agrees (deployment/FR-393/S1 to S7); a wait survives a lost caller: --wait is repeatable, --attach finds the newest run of a branch, a killed waiter leaves the run alone (deployment/FR-394/S1 to S4)
defmodule LagrangeHost.LoopHostPrepushBranchTest do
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
    "fakeq" => ~S"""
    #!/bin/sh
    # A fake heavy-run queue. enqueue prints the next id; status lists the lines of $STUB_QSTATUS; cancel ends a queued id
    # with exit 130 and the note; wait returns what cancel recorded, else $STUB_QWAIT.
    mkdir -p "$STUB_Q"
    case "$1" in
      enqueue) n=$(cat "$STUB_Q/n" 2>/dev/null || echo 0); n=$((n + 1)); echo $n > "$STUB_Q/n"; echo "enqueue $*" >> "$STUB_LOG"; echo "q$n" ;;
      status) printf 'holders:\n  none\nqueue:\n'; cat "$STUB_QSTATUS" 2>/dev/null; exit 0 ;;
      cancel) echo "cancel $2 $3 $4" >> "$STUB_LOG"; grep -vF -- "$2" "$STUB_QSTATUS" > "$STUB_QSTATUS.new"; mv "$STUB_QSTATUS.new" "$STUB_QSTATUS"; echo 130 > "$STUB_Q/$2.exit"; printf '%s\n' "$4" > "$STUB_Q/$2.log" ;;
      wait) echo "wait $2" >> "$STUB_LOG"; if [ -s "$STUB_Q/$2.exit" ]; then cat "$STUB_Q/$2.log"; exit "$(cat "$STUB_Q/$2.exit")"; fi; exit "${STUB_QWAIT:-0}" ;;
    esac
    """,
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* in $(pwd)" >> "$STUB_LOG"
    """,
    "systemd-run" => ~S"""
    #!/bin/sh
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
    """,
    "systemctl" => ~S"""
    #!/bin/sh
    case "$2" in
      list-units) [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
      is-active) [ -s "$STUB_ACTIVE" ] && grep -qx "$4" "$STUB_ACTIVE" ;;
      stop) echo "stop $3" >> "$STUB_LOG"; [ -f "$STUB_ACTIVE" ] && { grep -vx "$3" "$STUB_ACTIVE" > "$STUB_ACTIVE.new"; mv "$STUB_ACTIVE.new" "$STUB_ACTIVE"; }; exit 0 ;;
    esac
    """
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
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_prepush_owner" => user(),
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
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_ACTIVE", Path.join(dir, "active")},
      {"STUB_Q", Path.join(dir, "queue")},
      {"STUB_QSTATUS", Path.join(dir, "qstatus")},
      {"LAGRANGE_PREPUSH_POLL", "0.1"},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp helper(dir, args, extra \\ []),
    do:
      System.cmd(Path.join(dir, "bin/lagrange-prepush"), args,
        stderr_to_stdout: true,
        env: extra ++ env(dir)
      )

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp short(sha), do: String.slice(sha, 0, 8)
  defp run_file(dir, sha, ext), do: Path.join(logs(dir), "prepush-#{short(sha)}.#{ext}")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp starts(dir, sha),
    do: Enum.filter(log_lines(dir), &(&1 =~ "systemd-run unit=lagrange-prepush-#{short(sha)} "))

  defp active(dir),
    do: dir |> Path.join("active") |> File.read!() |> String.split("\n", trim: true)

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
    mirror = Path.join(dir, "srv/git/demo.git")
    base = git(~w(rev-parse develop), cd: mirror)
    File.write!(Path.join(dir, "active"), "")
    %{tmp_dir: dir, mirror: mirror, base: base}
  end

  # A commit on `branch` of the repository whose mirror is `mirror`, a child of `parent`; the push forces the branch.
  defp push_commit(dir, mirror, parent, branch) do
    work = if mirror =~ "other.git", do: "work-other", else: "work"
    work = Path.join(dir, work)

    sha =
      git(
        ~w(commit-tree -m #{branch}-#{System.unique_integer([:positive])} #{parent}^{tree} -p #{parent}),
        cd: work
      )

    git(~w(push #{mirror} +#{sha}:refs/heads/#{branch}), cd: work)
    sha
  end

  # A prepush run whose unit is still running: started through the helper, its exit file removed, its unit listed as
  # active and its log 200 lines long.
  defp running(dir, repo, branch, sha) do
    {_, 0} = helper(dir, repo ++ [branch, sha])
    File.rm!(run_file(dir, sha, "exit"))
    list_active(dir, "lagrange-prepush-#{short(sha)}")
    File.write!(run_file(dir, sha, "log"), Enum.map_join(1..200, &"line #{&1}\n"))
    sha
  end

  defp list_active(dir, unit),
    do: File.write!(Path.join(dir, "active"), Enum.join(active(dir) ++ [unit], "\n") <> "\n")

  # The queue stubs: every start enqueues, and a listed id is a queued run.
  defp use_queue(dir) do
    for name <- ~w(prepush.env prepush-demo.env prepush-other.env) do
      path = Path.join(home(dir), ".config/lagrange/#{name}")
      File.write!(path, "PREPUSH_QUEUE=#{Path.join(dir, "bin/fakeq")}\n", [:append])
    end
  end

  defp queued(dir, id),
    do: File.write!(Path.join(dir, "qstatus"), "  1. #{id}  waiting 0m 05s  prepush\n")

  defp enqueues(dir), do: Enum.count(log_lines(dir), &(&1 =~ ~r/^enqueue /))

  describe "deployment/FR-393/S1" do
    @describetag scenario: "deployment/FR-393/S1"

    test "a sibling start is refused naming the run and its wait command, and starts nothing",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      a = running(dir, [], "lane", push_commit(dir, mirror, base, "lane"))
      b = push_commit(dir, mirror, base, "lane")

      {out, 2} = helper(dir, ["lane", b])

      assert out =~ "lagrange-prepush-#{short(a)}", out
      assert out =~ "lagrange-prepush --wait #{short(a)}", out
      assert starts(dir, b) == []
      refute File.exists?(run_file(dir, b, "branch"))
      refute File.exists?(run_file(dir, a, "exit"))
      assert active(dir) == ["lagrange-prepush-#{short(a)}"]
    end

    test "a descendant of the live run is not refused", %{
      tmp_dir: dir,
      mirror: mirror,
      base: base
    } do
      a = running(dir, [], "lane", push_commit(dir, mirror, base, "lane"))
      child = push_commit(dir, mirror, a, "lane")

      {_, 0} = helper(dir, ["lane", child])
      assert length(starts(dir, child)) == 1
      assert run_file(dir, a, "exit") |> File.read!() |> String.trim() == "130"
    end
  end

  describe "deployment/FR-393/S2" do
    @describetag scenario: "deployment/FR-393/S2"

    test "--supersede cancels the sibling with exit 130 and a note and starts the new run",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      a = running(dir, [], "lane", push_commit(dir, mirror, base, "lane"))
      b = push_commit(dir, mirror, base, "lane")

      {out, 0} = helper(dir, ["--supersede", "lane", b])

      assert out =~ "unit lagrange-prepush-#{short(b)}", out
      assert run_file(dir, a, "exit") |> File.read!() |> String.trim() == "130"

      assert run_file(dir, a, "log")
             |> File.read!()
             |> String.trim_trailing()
             |> String.ends_with?("superseded by #{short(b)}")

      assert length(starts(dir, b)) == 1
      refute Enum.member?(active(dir), "lagrange-prepush-#{short(a)}")
    end
  end

  describe "deployment/FR-393/S3" do
    @describetag scenario: "deployment/FR-393/S3"

    for branch <- ["lane", "main"] do
      test "a same-sha start on #{branch} attaches, keeps the log and exits as the run exits",
           %{tmp_dir: dir, mirror: mirror, base: base} do
        branch = unquote(branch)
        a = running(dir, [], branch, push_commit(dir, mirror, base, branch))
        before_starts = length(starts(dir, a))

        task = Task.async(fn -> helper(dir, [branch, a]) end)
        File.write!(run_file(dir, a, "exit"), "3\n")
        {out, code} = Task.await(task, 60_000)

        assert code == 3, out
        assert out =~ "attached to #{short(a)}", out
        assert out =~ "unit lagrange-prepush-#{short(a)}", out
        assert out =~ "log #{run_file(dir, a, "log")}", out
        assert out =~ "exit #{run_file(dir, a, "exit")}", out

        assert dir
               |> run_file(a, "log")
               |> File.read!()
               |> String.split("\n", trim: true)
               |> length() == 200

        assert length(starts(dir, a)) == before_starts
        assert Enum.count(active(dir), &(&1 == "lagrange-prepush-#{short(a)}")) == 1
      end
    end
  end

  describe "deployment/FR-393/S4" do
    @describetag scenario: "deployment/FR-393/S4"

    test "another repository's branch of one name is not the same branch, and each start records its repository",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      a = running(dir, ["demo"], "lane", push_commit(dir, mirror, base, "lane"))
      other = Path.join(dir, "srv/git/other.git")
      other_base = git(~w(rev-parse develop), cd: other)
      c = push_commit(dir, other, other_base, "lane")

      {out, 0} = helper(dir, ["other", "lane", c])

      assert out =~ "unit lagrange-prepush-#{short(c)}", out
      assert length(starts(dir, c)) == 1
      assert run_file(dir, a, "repo") |> File.read!() |> String.trim() == "demo"
      assert run_file(dir, c, "repo") |> File.read!() |> String.trim() == "other"
    end

    test "a run written before the repository was recorded belongs to the first repository",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      a = running(dir, [], "lane", push_commit(dir, mirror, base, "lane"))
      File.rm!(run_file(dir, a, "repo"))
      b = push_commit(dir, mirror, base, "lane")

      {out, 2} = helper(dir, ["demo", "lane", b])
      assert out =~ "lagrange-prepush-#{short(a)}", out
    end
  end

  describe "deployment/FR-393/S5" do
    @describetag scenario: "deployment/FR-393/S5"

    test "a queued sibling is refused naming its queue id, and the queue holds one entry",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      use_queue(dir)
      a = push_commit(dir, mirror, base, "lane")
      {out, 0} = helper(dir, ["lane", a])
      assert out =~ "queued q1", out
      queued(dir, "q1")
      b = push_commit(dir, mirror, base, "lane")

      {out, 2} = helper(dir, ["lane", b])

      assert out =~ "q1", out
      assert out =~ "lagrange-prepush --wait #{short(a)}", out
      assert enqueues(dir) == 1
      refute File.exists?(run_file(dir, b, "queue"))
    end
  end

  describe "deployment/FR-393/S6" do
    @describetag scenario: "deployment/FR-393/S6"

    test "--supersede cancels a queued sibling through the queue with a note and queues the new run",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      use_queue(dir)
      a = push_commit(dir, mirror, base, "lane")
      {_, 0} = helper(dir, ["lane", a])
      queued(dir, "q1")
      b = push_commit(dir, mirror, base, "lane")

      {out, 0} = helper(dir, ["--supersede", "lane", b])

      assert out =~ "queued q2", out

      assert Enum.member?(log_lines(dir), "cancel q1 --note superseded by #{short(b)}"),
             Enum.join(log_lines(dir), "\n")

      {waited, 130} = helper(dir, ["--wait", short(a)])
      assert waited =~ "superseded by #{short(b)}", waited
    end
  end

  describe "deployment/FR-393/S7" do
    @describetag scenario: "deployment/FR-393/S7"

    test "a same-sha start on the queue path attaches and leaves the run's files alone",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      use_queue(dir)
      a = push_commit(dir, mirror, base, "lane")
      {_, 0} = helper(dir, ["lane", a])
      queued(dir, "q1")
      files = for ext <- ~w(queue branch repo), do: {ext, File.read!(run_file(dir, a, ext))}
      File.write!(run_file(dir, a, "log"), "queued log\n")

      {out, code} = helper(dir, ["lane", a], [{"STUB_QWAIT", "4"}])

      assert code == 4, out
      assert out =~ "attached to #{short(a)}", out
      assert out =~ "queued q1", out
      assert enqueues(dir) == 1

      assert for(ext <- ~w(queue branch repo), do: {ext, File.read!(run_file(dir, a, ext))}) ==
               files

      assert File.read!(run_file(dir, a, "log")) == "queued log\n"
    end
  end

  describe "deployment/FR-394/S1" do
    @describetag scenario: "deployment/FR-394/S1"

    test "a second wait on an ended run returns the same code and log tail",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      a = push_commit(dir, mirror, base, "lane")
      {_, 0} = helper(dir, ["lane", a])
      File.write!(run_file(dir, a, "exit"), "3\n")
      File.write!(run_file(dir, a, "log"), "** (Mix) the prepush failed\n")

      first = helper(dir, ["--wait", short(a)])
      second = helper(dir, ["--wait", short(a)])

      assert {out, 3} = first
      assert out =~ "the prepush failed"
      assert second == first
    end
  end

  describe "deployment/FR-394/S2" do
    @describetag scenario: "deployment/FR-394/S2"

    test "attach finds the newest run of the branch and exits as it exits",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      # A is the branch head and ended; B, its ancestor, runs and is the newer run.
      b0 = push_commit(dir, mirror, base, "lane")
      a = push_commit(dir, mirror, b0, "lane")
      {_, 0} = helper(dir, ["lane", a])
      b = running(dir, [], "lane", b0)
      File.touch!(run_file(dir, a, "branch"), {{2026, 11, 16}, {9, 0, 0}})
      File.touch!(run_file(dir, b, "branch"), {{2026, 11, 16}, {10, 0, 0}})

      task = Task.async(fn -> helper(dir, ["--attach", "demo", "lane"]) end)
      File.write!(run_file(dir, b, "exit"), "0\n")
      {out, code} = Task.await(task, 60_000)

      assert code == 0, out
      assert out =~ "lagrange-prepush-#{short(b)}", out
      refute out =~ short(a), out
    end
  end

  describe "deployment/FR-394/S3" do
    @describetag scenario: "deployment/FR-394/S3"

    test "a waiting caller that is killed leaves the run and its files as they were, and a new wait returns",
         %{tmp_dir: dir, mirror: mirror, base: base} do
      a = running(dir, [], "lane", push_commit(dir, mirror, base, "lane"))
      files = for ext <- ~w(branch repo seat log), do: {ext, File.read!(run_file(dir, a, ext))}

      port =
        Port.open({:spawn_executable, Path.join(dir, "bin/lagrange-prepush")}, [
          :binary,
          :stderr_to_stdout,
          :exit_status,
          args: ["--wait", short(a)],
          env: for({k, v} <- env(dir), do: {String.to_charlist(k), String.to_charlist(v)})
        ])

      {:os_pid, pid} = Port.info(port, :os_pid)
      {_, 0} = System.cmd("kill", ["-TERM", to_string(pid)])
      assert_receive {^port, {:exit_status, status}}, 10_000
      assert status != 0

      assert active(dir) == ["lagrange-prepush-#{short(a)}"]
      refute File.exists?(run_file(dir, a, "exit"))

      assert for(ext <- ~w(branch repo seat log), do: {ext, File.read!(run_file(dir, a, ext))}) ==
               files

      File.write!(run_file(dir, a, "exit"), "0\n")
      {out, 0} = helper(dir, ["--wait", short(a)])
      assert out =~ "passed", out
    end
  end

  describe "deployment/FR-394/S4" do
    @describetag scenario: "deployment/FR-394/S4"

    test "attach to a branch with no run exits 2 naming the branch", %{tmp_dir: dir} do
      {out, 2} = helper(dir, ["--attach", "demo", "lane"])
      assert out =~ "lane", out
    end
  end
end
