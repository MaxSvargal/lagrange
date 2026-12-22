defmodule Lagrange.Loop.WatchMachineParksTest do
  # protects: coding-loop/FR-795, a change held only by machine parks is
  # started by the watch once its base moved past the park, a bounded number
  # of times, while the steward retries nothing; a run the coder parked keeps
  # its change waiting.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Decide, Delivery, Gate, Inbox, Worktree}
  alias Lagrange.Loop.Steward.Pause
  alias Lagrange.Loop.Store.{Event, Lease, Loop, LoopMove, TaskRun}

  @one %{
    "c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "2.1 Second"])}),
    "d" => planned("status: approved\ndepends_on: [c]\n")
  }

  defp move_main!(root) do
    write!(root, "lib/fix.ex", "fix #{System.unique_integer([:positive])}")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])
    git!(root, ["rev-parse", "HEAD"])
  end

  # One live loop per change (`coding-loop/FR-293`): an earlier loop of `c`
  # that still holds its key ends before the next one starts.
  defp loop!(root, outcome \\ :waiting) do
    commit = git!(root, ["rev-parse", "HEAD"])

    for lease <- Lease |> Ash.Query.filter(repo_root == ^root) |> Ash.read!(),
        do: LoopMove.finish(Ash.get!(Loop, lease.loop_id), :failed)

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
        action: :start
      )

    git!(root, ["branch", Worktree.branch("c", String.slice(loop.id, 0, 8)), commit])
    if outcome, do: Ash.update!(loop, %{outcome: outcome}, action: :finish), else: loop
  end

  # A run of `loop` parked with `kind` on `task`, its base recorded at the park.
  defp parked!(root, loop, kind, opts \\ []) do
    task = opts[:task] || "1.1"
    ask = opts[:ask] || "the gate failed and named no step, a harness fault (harness)"

    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: "c",
          task: task,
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
        task: task,
        kind: "verdict",
        data: %{"task" => task, "verdict" => "waiting", "ask" => ask, "base" => loop.commit}
      },
      action: :record
    )

    run = Ash.update!(run, %{ask: ask, kind: kind}, action: :park)
    Inbox.raised(run)
    run
  end

  defp held!(root), do: Pause.pause(root, "person", "steward off")
  defp wait(decision, id), do: decision.waiting |> List.keyfind(id, 0) |> elem(1)

  @tag scenario: "coding-loop/FR-795/S1"
  test "a held steward does not hold the change", %{dir: dir} do
    root = repo!(dir, @one)
    loop = loop!(root)
    run = parked!(root, loop, "harness")
    held!(root)
    move_main!(root)

    decision = tick(root)

    assert decision.start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from]["c"] == Worktree.branch("c", String.slice(loop.id, 0, 8))

    assert %{state: :failed, ask: "withdrawn: retried on a moved base"} =
             Ash.get!(TaskRun, run.id)

    assert wait(decision, "d") =~ "retrying (harness, try 1 of 2)"
  end

  @tag scenario: "coding-loop/FR-795/S1"
  test "each machine kind is retried, and all the change's runs with it", %{dir: dir} do
    root = repo!(dir, @one)
    loop = loop!(root)

    for {kind, task} <- [{"base_moved", "1.1"}, {"stale_approval", "2.1"}] do
      parked!(root, loop, kind, task: task)
    end

    held!(root)
    move_main!(root)

    assert tick(root).start == [["c"]]
    assert Inbox.waiting(root) == []
  end

  @tag scenario: "coding-loop/FR-795/S1"
  test "an unmoved base waits and says it retries", %{dir: dir} do
    root = repo!(dir, @one)
    parked!(root, loop!(root), "harness")
    held!(root)

    decision = tick(root)

    assert decision.start == []
    assert wait(decision, "c") =~ "retrying (harness, try 1 of 2)"
    assert wait(decision, "d") =~ "retrying (harness, try 1 of 2)"
    assert [%{state: :waiting}] = Inbox.waiting(root)
  end

  @tag scenario: "coding-loop/FR-795/S1"
  test "a task's retries are bounded over its loops", %{dir: dir} do
    root = repo!(dir, @one)
    held!(root)

    for try <- 1..2 do
      parked!(root, loop!(root), "harness")
      move_main!(root)
      decision = tick(root)
      assert decision.start == [["c"]]
      assert wait(decision, "d") =~ "retrying (harness, try #{try} of 2)"
    end

    run = parked!(root, loop!(root), "harness")
    move_main!(root)
    decision = tick(root)

    assert decision.start == []
    assert wait(decision, "c") =~ "its 2 machine retries are spent"
    assert wait(decision, "c") =~ String.slice(run.id, 0, 8)
    assert [%{state: :waiting}] = Inbox.waiting(root)
  end

  @tag scenario: "coding-loop/FR-795/S1"
  test "a recorded answer keeps the park for its delivery", %{dir: dir} do
    root = repo!(dir, @one)
    loop = loop!(root)
    run = parked!(root, loop, "harness")
    held!(root)
    {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "run it again", by: "orchestrator")
    move_main!(root)

    tick(root, start: fn _, _, _ -> :ok end)
    refute Ash.get!(TaskRun, run.id).ask =~ "withdrawn"
  end

  @tag scenario: "coding-loop/FR-795/S2"
  test "an agent park still waits", %{dir: dir} do
    root = repo!(dir, @one)
    loop = loop!(root)
    parked!(root, loop, "harness")

    agent =
      parked!(root, loop, "agent", task: "2.1", ask: "blocked: which currency does it post?")

    held!(root)
    move_main!(root)

    decision = tick(root)

    assert decision.start == []
    assert wait(decision, "c") =~ "which currency does it post?"
    assert wait(decision, "c") =~ String.slice(agent.id, 0, 8)
    assert length(Inbox.waiting(root)) == 2
  end

  @tag scenario: "coding-loop/FR-795/S2"
  test "a gate stopped at its wall time is not retried unchanged", %{dir: dir} do
    root = repo!(dir, @one)
    parked!(root, loop!(root), "wall_time", ask: "the gate was stopped at its wall time")
    held!(root)
    move_main!(root)

    assert tick(root).start == []
    assert [%{state: :waiting}] = Inbox.waiting(root)
  end

  @tag scenario: "coding-loop/FR-795/S1"
  test "a machine park records the base its branch held", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    main = git!(root, ["rev-parse", "main"])

    check = fn d, _gate, _base, _opts ->
      if File.exists?(Path.join(d, "lib/a.ex")), do: Gate.parse("boom\n", 1), else: check(d)
    end

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: check)

    assert [%{data: %{"verdict" => "waiting", "base" => ^main}}] = events(loop, "verdict")
    assert [%{kind: "harness"}] = runs(loop)
  end

  @tag scenario: "coding-loop/FR-10465/S1"
  test "a machine park past its backoff is retried on an unmoved base, steward or not", %{
    dir: dir
  } do
    root = repo!(dir, @one)
    loop = loop!(root)
    run = parked!(root, loop, "harness")
    later = DateTime.add(DateTime.utc_now(), 16 * 60)

    assert tick(root, start: fn _, _, _ -> :ok end).start == []
    assert [%{state: :waiting}] = Inbox.waiting(root)

    decision = tick(root, now: later)

    assert decision.start == [["c"]]
    assert %{ask: "withdrawn: retried after its backoff"} = Ash.get!(TaskRun, run.id)
  end

  @tag scenario: "coding-loop/FR-10465/S2"
  test "spent machine retries become one orchestrator item per cause", %{dir: dir} do
    root = repo!(dir, @one)
    held!(root)

    for _try <- 1..2 do
      parked!(root, loop!(root), "harness")
      move_main!(root)
      assert tick(root).start == [["c"]]
    end

    loop = loop!(root)
    first = parked!(root, loop, "harness")
    second = parked!(root, loop, "harness", task: "2.1")
    move_main!(root)

    decision = tick(root)
    tick(root)

    assert decision.start == []
    assert wait(decision, "c") =~ "waits on item machine:harness"

    assert [item] =
             for(i <- Inbox.items(root), String.starts_with?(i.key || "", "machine:"), do: i)

    assert item.key == "machine:harness"
    assert item.addressee == "orchestrator"
    assert Enum.sort(item.data["runs"]) == Enum.sort([first.id, second.id])
    refute Enum.any?(Inbox.items(root), &String.starts_with?(&1.key || "", "raised:"))
  end

  @tag scenario: "coding-loop/FR-10466/S1"
  test "a run waiting with no ask in an ended loop is withdrawn and its change starts", %{
    dir: dir
  } do
    root = repo!(dir, @one)
    loop = loop!(root)

    run =
      TaskRun
      |> Ash.create!(
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "c"},
        action: :start
      )
      |> Ash.update!(%{ask: nil}, action: :park)

    later = DateTime.add(DateTime.utc_now(), 31 * 60)
    assert Inbox.orphans(root) == []
    assert [_] = Inbox.orphans(root, later)
    assert Lagrange.Loop.Orchestrator.brief(root, now: later).body =~ "orphans: 1 waiting run(s)"

    decision = tick(root, now: later)

    assert decision.start == [["c"]]
    assert %{state: :failed, ask: "withdrawn: " <> _} = Ash.get!(TaskRun, run.id)
    assert Inbox.orphans(root, later) == []
  end

  @tag scenario: "coding-loop/FR-10472/S1"
  test "a machine park in a live loop resumes after its backoff and asks once spent", %{dir: dir} do
    root = repo!(dir, @one)
    loop = loop!(root, nil)
    run = parked!(root, loop, "harness")
    start = fn _, _, _ -> :ok end

    tick(root, start: start)
    assert Delivery.recorded(root) == []

    tick(root, start: start, now: DateTime.add(DateTime.utc_now(), 16 * 60))
    assert [{%{id: id}, item}] = Delivery.recorded(root)
    assert id == run.id
    assert {item.decision, item.decided_by} == {"resume", "rule:machine"}

    for _try <- 1..2,
        do:
          Ash.create!(
            Event,
            %{
              loop_id: loop.id,
              repo_root: root,
              change: "c",
              task: "1.1",
              kind: "answered",
              data: %{"answered_by" => "rule:machine"}
            },
            action: :record
          )

    Ash.update!(item, %{}, action: :close)
    tick(root, start: start, now: DateTime.add(DateTime.utc_now(), 86_400))
    assert Delivery.recorded(root) == []

    assert [%{key: "machine:harness", addressee: "orchestrator"}] =
             Enum.filter(Inbox.items(root), &(inspect(&1) =~ "harness"))
  end

  @tag scenario: "coding-loop/FR-10472/S2"
  test "a machine park beside an agent's ask resumes and the ask waits", %{dir: dir} do
    root = repo!(dir, @one)
    loop = loop!(root)
    run = parked!(root, loop, "harness")
    parked!(root, loop, "agent", task: "2.1", ask: "which sku?")

    tick(root, start: fn _, _, _ -> :ok end, now: DateTime.add(DateTime.utc_now(), 16 * 60))

    assert [{%{id: id}, _item}] = Delivery.recorded(root)
    assert id == run.id
  end
end
