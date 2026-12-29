defmodule Lagrange.Loop.WatchKeepsWorkRunningTest do
  # protects: coding-loop/FR-1963, coding-loop/FR-1945, coding-loop/FR-1946 and coding-loop/FR-10234,
  # the watch ends a run unit its loop no longer needs, starts a change whose
  # newest loop ended with open tasks, and drops or retries asks no answer is
  # needed for.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Worktree}
  alias Lagrange.Loop.Store.{Event, Hold, Loop, LoopMove, TaskRun}

  @one %{
    "c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "2.1 Second"])}),
    "d" => planned("status: approved\ndepends_on: [c]\n")
  }

  @single %{
    "c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])}),
    "d" => planned("status: approved\ndepends_on: [c]\n")
  }

  defp move_main!(root) do
    write!(root, "lib/fix.ex", "fix #{System.unique_integer([:positive])}")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])
  end

  defp loop!(root, outcome) do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
        action: :start
      )

    git!(root, ["branch", Worktree.branch("c", String.slice(loop.id, 0, 8)), commit])
    if outcome, do: Ash.update!(loop, %{outcome: outcome}, action: :finish), else: loop
  end

  defp parked!(root, loop, kind, ask) do
    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: "c",
          task: "1.1",
          branch: Worktree.branch("c", String.slice(loop.id, 0, 8))
        },
        action: :start
      )

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        task_run_id: run.id,
        repo_root: root,
        change: "c",
        task: "1.1",
        kind: "verdict",
        data: %{"task" => "1.1", "verdict" => "waiting", "ask" => ask, "base" => loop.commit}
      },
      action: :record
    )

    Ash.update!(run, %{ask: ask, kind: kind}, action: :park)
  end

  defp held!(root, loop, hold) do
    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: "c",
          task: "1.1",
          branch: Worktree.branch("c", String.slice(loop.id, 0, 8))
        },
        action: :start
      )

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        task_run_id: run.id,
        repo_root: root,
        change: "c",
        task: "1.1",
        kind: "verdict",
        data: %{"task" => "1.1", "verdict" => "held", "hold" => hold}
      },
      action: :record
    )

    Ash.update!(run, %{}, action: :hold)
  end

  defp wait(decision, id), do: decision.waiting |> List.keyfind(id, 0) |> elem(1)

  # A systemctl that lists `units` as active run units, names one control group
  # for each and records every call.
  defp systemctl!(dir, units) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    calls = Path.join(dir, "calls")
    listed = Path.join(dir, "units")
    File.write!(listed, Enum.map_join(units, "", &"#{&1}.service loaded active running run\n"))

    File.write!(Path.join(bin, "systemctl"), """
    #!/bin/sh
    echo "systemctl $*" >> #{calls}
    case "$*" in
      *list-units*) cat #{listed} ;;
      *ControlGroup*) echo /unit.slice ;;
    esac
    """)

    File.write!(Path.join(bin, "journalctl"), "#!/bin/sh\nexit 0\n")
    for f <- ~w(systemctl journalctl), do: File.chmod!(Path.join(bin, f), 0o755)
    %{bin: bin, calls: calls}
  end

  defp cgroup!(dir, pids) do
    cgroups = Path.join(dir, "cgroups")
    File.mkdir_p!(Path.join(cgroups, "unit.slice"))
    File.write!(Path.join([cgroups, "unit.slice", "cgroup.procs"]), Enum.join(pids, "\n"))
    cgroups
  end

  defp calls(%{calls: calls}),
    do: if(File.exists?(calls), do: File.read!(calls) |> String.split("\n", trim: true), else: [])

  # Paused, so a unit tick starts nothing of its own.
  defp unit_tick(root, stub, cgroups) do
    Ash.create!(
      Hold,
      %{repo_root: root, target: "all", reason: "test", by: "person", lifts: "resume"},
      action: :place
    )

    tick(root, start: :unit, path: stub.bin, cgroups: cgroups)
  end

  describe "run units" do
    @tag scenario: "coding-loop/FR-1963/S1"
    test "the unit of a loop that already ended is stopped", %{dir: dir} do
      root = repo!(dir, @one, config: "[stale_after: -1]")
      loop = loop!(root, :failed)
      unit = "lagrange-loop-" <> String.slice(loop.id, 0, 8)
      stub = systemctl!(dir, [unit])

      unit_tick(root, stub, cgroup!(dir, []))

      assert "systemctl --user stop #{unit}" in calls(stub)

      assert [%{data: %{"reason" => "its loop already ended failed"}}] =
               events(loop, "unit_stopped")
    end

    @tag scenario: "coding-loop/FR-1963/S2"
    test "a silent live loop with no agent process ends as an orphan", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1]")
      loop = loop!(root, nil)
      unit = "lagrange-loop-" <> String.slice(loop.id, 0, 8)
      stub = systemctl!(dir, [unit])

      unit_tick(root, stub, cgroup!(dir, [System.pid()]))

      assert "systemctl --user stop #{unit}" in calls(stub)
      assert [%{data: %{"reason" => reason}}] = events(loop, "unit_stopped")
      assert reason =~ "no agent process"
      assert Ash.get!(Loop, loop.id).outcome == :failed
      assert [_] = events(loop, "orphaned")
    end

    @tag scenario: "coding-loop/FR-12304/S2"
    test "a live loop whose gate waits for a check seat is left alone", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1, silent_stop_after: -1]")
      loop = loop!(root, nil)
      unit = "lagrange-loop-" <> String.slice(loop.id, 0, 8)
      stub = systemctl!(dir, [unit])

      Ash.create!(Event, %{loop_id: loop.id, repo_root: root, kind: "seat_wait", data: %{}},
        action: :record
      )

      unit_tick(root, stub, cgroup!(dir, [System.pid()]))

      refute "systemctl --user stop #{unit}" in calls(stub)
      assert Ash.get!(Loop, loop.id).outcome == nil
    end

    @tag scenario: "coding-loop/FR-1963/S2"
    test "a silent live loop whose agent still runs is left alone", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1]")
      loop = loop!(root, nil)
      unit = "lagrange-loop-" <> String.slice(loop.id, 0, 8)
      stub = systemctl!(dir, [unit])
      port = Port.open({:spawn_executable, System.find_executable("sleep")}, args: ["30"])
      {:os_pid, agent} = Port.info(port, :os_pid)

      unit_tick(root, stub, cgroup!(dir, [System.pid(), agent]))
      Port.close(port)

      refute "systemctl --user stop #{unit}" in calls(stub)
      assert Ash.get!(Loop, loop.id).outcome == nil
    end

    @tag scenario: "coding-loop/FR-1963/S2"
    test "a silent live loop whose gate still runs is left alone", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1]")
      loop = loop!(root, nil)
      unit = "lagrange-loop-" <> String.slice(loop.id, 0, 8)
      stub = systemctl!(dir, [unit])

      port =
        Port.open({:spawn_executable, System.find_executable("erl")}, [
          :binary,
          args: [
            "-noshell",
            "-eval",
            ~s{io:format("up~n"), timer:sleep(30000)},
            "-extra",
            "mix",
            "precommit"
          ]
        ])

      {:os_pid, gate} = Port.info(port, :os_pid)
      assert_receive {^port, {:data, "up" <> _}}, 10_000

      unit_tick(root, stub, cgroup!(dir, [System.pid(), gate]))
      System.cmd("kill", [to_string(gate)])

      refute "systemctl --user stop #{unit}" in calls(stub)
      assert Ash.get!(Loop, loop.id).outcome == nil
    end

    # On 178 from 2026-12-13 to 15, 74 of 86 orphans were loops whose own `mix format`,
    # step or deps child still ran, silent while it waited on the build lock.
    for task <- ~w(format gatehouse.step deps.get deps.compile compile) do
      @tag scenario: "coding-loop/FR-10149/S1"
      test "a silent live loop whose runner child mix #{task} still runs is left alone",
           %{dir: dir} do
        root = repo!(dir, @one, config: "[limit_wait: -1]")
        loop = loop!(root, nil)
        unit = "lagrange-loop-" <> String.slice(loop.id, 0, 8)
        stub = systemctl!(dir, [unit])
        child = vm!(["mix", unquote(task), "lib/a.ex"])

        unit_tick(root, stub, cgroup!(dir, [System.pid(), child]))
        System.cmd("kill", [to_string(child)])

        refute "systemctl --user stop #{unit}" in calls(stub)
        assert Ash.get!(Loop, loop.id).outcome == nil
      end
    end
  end

  # A VM whose argv ends in `extra`, as a runner's `mix` child shows it.
  defp vm!(extra) do
    port =
      Port.open({:spawn_executable, System.find_executable("erl")}, [
        :binary,
        args: ["-noshell", "-eval", ~s{io:format("up~n"), timer:sleep(30000)}, "-extra" | extra]
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    assert_receive {^port, {:data, "up" <> _}}, 10_000
    pid
  end

  describe "an ended loop with open tasks" do
    @tag scenario: "coding-loop/FR-1945/S1"
    test "a converged loop's change starts again on the next base commit", %{dir: dir} do
      root = repo!(dir, @one)
      loop = loop!(root, :converged)

      decision = tick(root)
      assert decision.start == []
      assert wait(decision, "c") =~ "ended converged with open tasks at this base commit"
      assert wait(decision, "d") =~ "c, which starts again on the next base commit"

      move_main!(root)
      assert tick(root).start == [["c"]]
      assert_received {:started, "code", ["c"], opts}
      assert opts[:from]["c"] == Worktree.branch("c", String.slice(loop.id, 0, 8))
    end

    @tag scenario: "coding-loop/FR-1945/S2"
    test "a change whose newest loop waits on an ask names the ask", %{dir: dir} do
      root = repo!(dir, @one)
      loop = loop!(root, :waiting)
      run = parked!(root, loop, "agent", "blocked: which currency does it post?")
      move_main!(root)

      decision = tick(root)

      assert decision.start == []
      assert wait(decision, "c") =~ "which currency does it post?"
      assert wait(decision, "c") =~ String.slice(run.id, 0, 8)
    end

    @tag scenario: "coding-loop/FR-2235/S1"
    test "a change whose run a blocked note holds names the hold, not an ask", %{dir: dir} do
      root = repo!(dir, @single)
      loop = loop!(root, :waiting)
      run = held!(root, loop, "change:x")
      move_main!(root)

      decision = tick(root)
      short = String.slice(run.id, 0, 8)

      assert decision.start == []
      assert wait(decision, "c") == "its run #{short} holds on change:x, which lifts by itself"
      assert wait(decision, "d") =~ "c, whose run #{short} holds on change:x"
      refute wait(decision, "d") =~ "ask"
    end
  end

  describe "a loop parked only on holds" do
    @tag scenario: "coding-loop/FR-10234/S1"
    test "frees its change, and the change's other task starts", %{dir: dir} do
      root = repo!(dir, @one)
      loop = loop!(root, :waiting)
      run = held!(root, loop, "change:x")

      assert tick(root).start == [["c"]]
      assert_received {:started, "code", ["c"], _opts}
      assert Ash.get!(Loop, loop.id).outcome == :converged
      assert Ash.get!(TaskRun, run.id).state == :waiting
    end

    @tag scenario: "coding-loop/FR-10234/S2"
    test "the change waits on the hold after the next loop, and starts once it lifts",
         %{dir: dir} do
      root = repo!(dir, @one)
      run = held!(root, loop!(root, :waiting), "change:x")
      assert %{start: [["c"]], loops: [next]} = tick(root)
      LoopMove.finish(next, :converged)
      move_main!(root)

      decision = tick(root)
      assert decision.start == []
      assert wait(decision, "c") =~ "holds on change:x, which lifts by itself"

      Inbox.withdraw_run(root, run, "the hold change:x lifted")
      move_main!(root)
      assert tick(root).start == [["c"]]
    end
  end

  defp askless!(root, loop) do
    TaskRun
    |> Ash.create!(
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "c",
        task: "1.1",
        branch: Worktree.branch("c", String.slice(loop.id, 0, 8))
      },
      action: :start
    )
    |> Ash.update!(%{}, action: :hold)
  end

  defp hours_on(h), do: DateTime.add(DateTime.utc_now(), h * 3600)

  # On 178 run 9a763f23 stood `waiting` with no recorded ask for five days.
  describe "a run waiting with no recorded ask" do
    test "is withdrawn past the bound, and its change starts again", %{dir: dir} do
      root = repo!(dir, @single)
      run = askless!(root, loop!(root, :waiting))

      assert tick(root).start == []
      assert Ash.get!(TaskRun, run.id).state == :waiting

      assert tick(root, now: hours_on(3)).start == [["c"]]
      withdrawn = Ash.get!(TaskRun, run.id)
      assert withdrawn.state == :failed
      assert withdrawn.ask =~ "withdrawn: it waited with no recorded ask for over 2 h"
    end

    test "a run held on a wait stays", %{dir: dir} do
      root = repo!(dir, @single)
      run = held!(root, loop!(root, :waiting), "change:x")

      tick(root, now: hours_on(3))
      assert Ash.get!(TaskRun, run.id).state == :waiting
    end

    @tag scenario: "coding-loop/FR-10469/S1"
    test "a change hold is read again once a pin moves on the base", %{dir: dir} do
      root = repo!(dir, @single)
      run = held!(root, loop!(root, :waiting), "change:x")

      assert tick(root).start == []
      assert Ash.get!(TaskRun, run.id).state == :waiting

      write!(root, "mix.lock", "%{ash_sdui: \"25d5e65\"}\n")
      git!(root, ["add", "-A"])
      git!(root, ["commit", "-q", "-m", "pin ash_sdui"])

      assert tick(root).start == [["c"]]

      assert Ash.get!(TaskRun, run.id).ask ==
               "withdrawn: the hold change:x is read again: mix.lock moved on the base"
    end
  end

  describe "asks" do
    @tag scenario: "coding-loop/FR-1946/S1"
    test "the ask of a run a newer loop superseded is withdrawn", %{dir: dir} do
      root = repo!(dir, @one)
      old = loop!(root, nil)
      run = parked!(root, old, "agent", "blocked: an old question")
      LoopMove.finish(old, :failed)
      newer = loop!(root, :failed)

      tick(root)

      assert Ash.get!(TaskRun, run.id).ask ==
               "withdrawn: its loop was superseded by loop #{String.slice(newer.id, 0, 8)}"

      assert Inbox.waiting(root) == []
    end

    test "a loop refused at start supersedes no waiting run", %{dir: dir} do
      root = repo!(dir, @one)
      run = parked!(root, loop!(root, nil), "agent", "blocked: a live question")

      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :refused)

      tick(root)

      assert Ash.get!(TaskRun, run.id).ask == "blocked: a live question"
    end

    @tag scenario: "coding-loop/FR-1946/S2"
    test "a harness park is retried once the host's load is under its cores", %{dir: dir} do
      root = repo!(dir, @one)
      run = parked!(root, loop!(root, :waiting), "harness", "the gate failed, a harness fault")

      held = tick(root, host_load: fn -> 1.0e6 end)
      assert held.start == []
      assert [%{state: :waiting}] = Inbox.waiting(root)

      assert tick(root, host_load: fn -> 0.0 end).start == [["c"]]
      assert %{ask: "withdrawn: retried on a moved base"} = Ash.get!(TaskRun, run.id)
    end
  end
end
