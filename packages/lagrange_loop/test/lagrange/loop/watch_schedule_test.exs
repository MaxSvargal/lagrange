# protects: coding-loop/FR-293 a change a live or parked loop holds a key on is no start candidate, so the watch never asks LoopMove.start for it; coding-loop/FR-588 a line of changes takes one slot, so a free slot is not read as full; coding-loop/FR-325 a platform crash after a failure of the change itself starts again after its backoff; coding-loop/FR-324 an error of the loop database is a platform crash; the watch journal names a waiting change only when its reason changes
defmodule Lagrange.Loop.WatchScheduleTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Watch
  alias Lagrange.Loop.Store.{Event, Loop, LoopMove, TaskRun}

  defp row(id, apps) do
    %{
      id: id,
      status: "approved",
      planned: true,
      plan_ready: false,
      open: [],
      dangling: [],
      priority: nil,
      locks: [],
      apps: apps,
      tasks: 1,
      specs: true
    }
  end

  defp ctx(extra) do
    Map.merge(
      %{
        paused: nil,
        limit: 8,
        live: [],
        others: %{},
        plan_approval: :auto,
        line_tasks: 0,
        line_affinity: 1.0,
        followups: MapSet.new(),
        followups_max: 10,
        ran: MapSet.new(),
        planning: MapSet.new()
      },
      extra
    )
  end

  @tag scenario: "coding-loop/FR-293/S5"
  @tag subject: "coding-loop/FR-293/S5/the-watch"
  test "a change a parked loop holds waits on that loop and is not started", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})})

    {:ok, loop} =
      LoopMove.start(%{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: "x"})

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c/1"},
        action: :start
      )

    Ash.update!(run, %{ask: "which sku?", ref: "refs/loop/c/1.1"}, action: :park)
    {:ok, _} = LoopMove.park(Ash.get!(Loop, loop.id))
    Ash.create!(Event, %{loop_id: loop.id, repo_root: root, kind: "orphaned"}, action: :record)

    decision = tick(root)

    assert decision.start == []
    refute_received {:started, _, _, _}
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason == "task 1.1 waits on #{String.slice(run.id, 0, 8)}"
    assert events(loop, "start_refused") == []
  end

  @tag scenario: "coding-loop/FR-588/S2"
  @tag subject: "coding-loop/FR-588/S2/one-free-slot"
  test "a line of several changes takes one free slot" do
    slots = %{dir: "/pool", size: 2, free: 1, waiting: 0, parked: [], running: 1}
    rows = [row("a", ["app"]), row("b", ["app"]), row("c", ["other"])]

    decision = Watch.decide(rows, ctx(%{slots: slots, line_tasks: 10}))

    assert decision.start == [["a", "b"]]
    assert [{"c", reason}] = decision.waiting
    assert reason == "no free slot of /pool: 0 held by parked loops (), 1 by running loops"
  end

  @tag scenario: "coding-loop/FR-325/S2"
  @tag subject: "coding-loop/FR-325/S2/after-a-failure-on-merits"
  test "a platform crash after a failure on merits starts again after its backoff", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})})

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    Watch.run_started(root, opts[:loop].id, runner: fn _, _, _, _ -> raise "boom" end)

    first = hd(events(opts[:loop], "crashed"))
    assert tick(root, now: DateTime.add(first.inserted_at, 7 * 3600)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    second = opts[:loop]

    Watch.run_started(root, second.id,
      runner: fn _, _, _, _ ->
        reraise %KeyError{key: :proofs, term: %{}}, [{Lagrange.Loop.Preflight, :shared, 2, []}]
      end,
      identity: "A"
    )

    crashed = hd(events(second, "crashed"))
    assert crashed.data["class"] == "platform"

    soon = DateTime.add(crashed.inserted_at, 3 * 60)
    assert {"c", reason} = List.keyfind(tick(root, identity: "A", now: soon).waiting, "c", 0)
    assert reason =~ "ended in a platform crash"

    later = DateTime.add(crashed.inserted_at, 11 * 60)
    assert tick(root, identity: "A", now: later).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-324/S4"
  @tag subject: "coding-loop/FR-324/S4/the-loop-database"
  test "an error of the loop database is a platform crash" do
    canceled =
      "bulk query update: Lagrange.Loop.Store.Hold.lift\n\n* ** (Postgrex.Error) ERROR 57014 " <>
        "(query_canceled) canceling statement due to user request"

    assert Lagrange.Loop.Crashes.class(:error, %RuntimeError{message: canceled}, []) ==
             "platform"

    assert Lagrange.Loop.Crashes.class(:error, %RuntimeError{message: "a test failed"}, []) ==
             "change"
  end

  test "the journal names a waiting change only when its reason changes" do
    before = %{commit: "abc", start: [], plan: [], waiting: [{"a", "x"}, {"b", "y"}, {"d", "z"}]}
    now = %{commit: "abc", start: [], plan: [], waiting: [{"a", "x"}, {"b", "w"}, {"e", "v"}]}

    text = Watch.summary(now, before)

    assert text =~ "waiting 3, 2 changed"
    refute text =~ "\n  a: x"
    assert text =~ "\n  b: w"
    assert text =~ "\n  e: v"
    assert text =~ "\n  1 no longer wait"
    assert Watch.summary(now) =~ "\n  a: x"
  end
end
