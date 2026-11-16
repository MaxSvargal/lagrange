defmodule Lagrange.Loop.WatchUnitTest do
  # protects: coding-loop/FR-262 each loop runs in its own unit and outlives the watch
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Loop
  alias Lagrange.Loop.{Watch, Worktree}

  @two %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])})}

  # A `systemd-run` that records its arguments and runs the command after
  # `--` as a separate process, starting it again while it exits with a
  # `RestartForceExitStatus` code, up to `StartLimitBurst` starts; a
  # `systemctl` that answers from the unit's state file; a `mix` that
  # records its arguments, waits for a line on `release` and exits with
  # `exit`'s code.
  defp fakes(dir, code) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))
    File.write!(Path.join(bin, "exit"), "#{code}\n")
    for fifo <- ["release", "done"], do: {_, 0} = System.cmd("mkfifo", [Path.join(bin, fifo)])

    script!(bin, "systemd-run", """
    printf '%s\\n' "$*" >> #{bin}/systemd-run.calls
    unit= codes= burst=1
    while [ "$1" != "--" ]; do
      case "$1" in
        --unit) unit=$2; shift ;;
        -p) case "$2" in
              RestartForceExitStatus=*) codes=${2#*=} ;;
              StartLimitBurst=*) burst=${2#*=} ;;
            esac; shift ;;
      esac
      shift
    done
    shift
    echo active > #{bin}/units/$unit
    (
      starts=0
      while :; do
        "$@"; status=$?; starts=$((starts + 1))
        case " $codes " in *" $status "*) [ $starts -lt $burst ] && continue ;; esac
        break
      done
      echo inactive > #{bin}/units/$unit
      echo "$starts" > #{bin}/done
    ) > /dev/null 2>&1 &
    """)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *ActiveState*) for u; do :; done; cat #{bin}/units/$u 2>/dev/null || echo inactive ;;
    esac
    """)

    script!(bin, "mix", """
    printf '%s\\n' "$*" >> #{bin}/mix.calls
    [ "$(cat #{bin}/exit)" = 0 ] && read _ < #{bin}/release
    exit "$(cat #{bin}/exit)"
    """)

    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp watch(root, bin) do
    Watch.tick(root,
      base: "main",
      worktrees: Path.join(Path.dirname(root), "worktrees"),
      path: bin <> ":" <> System.get_env("PATH", "")
    )
  end

  defp calls(bin, name),
    do: bin |> Path.join(name) |> File.read!() |> String.split("\n", trim: true)

  defp done(bin), do: bin |> Path.join("done") |> then(&System.cmd("cat", [&1])) |> elem(0)

  @tag scenario: "coding-loop/FR-262/S1"
  test "a watch restart ends no loop", %{dir: dir} do
    root = repo!(dir, @two)
    bin = fakes(dir, 0)

    assert watch(root, bin).start == [["c"]]
    [loop] = Watch.live(root) |> Enum.map(& &1.loop)
    run = String.slice(loop.id, 0, 8)
    assert loop.owner == "lagrange-loop-" <> run

    [call] = calls(bin, "systemd-run.calls")
    assert call =~ "--user --unit lagrange-loop-#{run} "
    assert call =~ " lagrange.loop run c --loop #{run} --base main"

    assert watch(root, bin).start == []
    assert events(loop, "orphaned") == []
    assert [_] = calls(bin, "systemd-run.calls")
    assert Ash.get!(Loop, loop.id).outcome == nil

    {_, 0} = System.cmd("sh", ["-c", "echo go > #{bin}/release"])
    assert done(bin) == "1\n"
    assert [_] = calls(bin, "mix.calls")
  end

  @tag scenario: "coding-loop/FR-475/S1"
  test "the unit reaps the processes of its run under a pool user when it stops", %{dir: dir} do
    root = repo!(dir, @two)
    bin = fakes(dir, 0)

    assert watch(root, bin).start == [["c"]]
    [loop] = Watch.live(root) |> Enum.map(& &1.loop)
    run = String.slice(loop.id, 0, 8)

    [call] = calls(bin, "systemd-run.calls")
    assert call =~ "-p ExecStopPost="
    assert call =~ " lagrange.loop reap --loop #{run}"
    assert call =~ "--setenv LAGRANGE_LOOP_RUN=#{run}"

    {_, 0} = System.cmd("sh", ["-c", "echo go > #{bin}/release"])
    assert done(bin) == "1\n"
  end

  @tag scenario: "coding-loop/FR-262/S2"
  test "an exit 75 starts the loop again, at most three times", %{dir: dir} do
    root = repo!(dir, @two)
    bin = fakes(dir, 75)

    assert watch(root, bin).start == [["c"]]
    [call] = calls(bin, "systemd-run.calls")
    assert call =~ "-p RestartForceExitStatus=75"
    assert call =~ "-p StartLimitIntervalSec=infinity"

    assert done(bin) == "4\n"
    [first | _] = mix = calls(bin, "mix.calls")
    assert length(mix) == 4
    assert Enum.uniq(mix) == [first]
  end

  @tag scenario: "coding-loop/FR-262/S2"
  test "a start again of the unit continues on the loop's branch with the first task kept",
       %{dir: dir} do
    root = repo!(dir, @two)

    loop =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )

    run = String.slice(loop.id, 0, 8)
    worktree = Path.join([Path.dirname(root), "worktrees", run])
    branch = Worktree.branch("c", run)
    git!(root, ["worktree", "add", "-q", "-b", branch, worktree, "main"])
    path = Path.join(worktree, "openspec/changes/c/tasks.md")
    File.write!(path, String.replace(File.read!(path), "- [ ] 1.1", "- [x] 1.1"))
    write!(worktree, "lib/a.ex", "a")
    git!(worktree, ["add", "-A"])
    git!(worktree, ["commit", "-q", "-m", "c 1.1: First"])
    tip = git!(root, ["rev-parse", branch])
    loop = Ash.update!(loop, %{worktree: worktree}, action: :place)

    {{:ok, :converged, again}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/b.ex" => "b"}}], loop: loop)

    assert again.id == loop.id
    assert git!(root, ["merge-base", "--is-ancestor", tip, branch]) == ""
    assert subjects(root, branch, tip) == ["Second"]
  end

  @tag scenario: "coding-loop/FR-262/S3"
  test "no systemd-run: the loop runs inside the watch", %{dir: dir} do
    root = repo!(dir, @two)
    test = self()
    steps = [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}]

    assert %{start: [["c"]]} =
             Watch.tick(root,
               base: "main",
               worktrees: Path.join(Path.dirname(root), "worktrees"),
               path: Path.join(dir, "empty"),
               agent: ScriptedAgent,
               agent_opts: [script: ScriptedAgent.start(steps)],
               check: fn d, _gate, _base, _opts -> check(d) end,
               preflight: false,
               prepare: false,
               land: false,
               progress: fn line -> send(test, {:line, self(), line}) end
             )

    assert_receive {:line, runner, _}, 30_000
    assert runner != self()
    ref = Process.monitor(runner)
    assert_receive {:DOWN, ^ref, :process, _, _}, 60_000

    [loop] = Ash.read!(Loop) |> Enum.filter(&(&1.repo_root == root))
    assert loop.owner == System.pid()
    assert loop.outcome == :converged
  end
end
