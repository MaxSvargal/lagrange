# protects: coding-loop/FR-10294 a stop naming its unready prerequisite in `waits_on` holds the run
# until the prerequisite is on the base; coding-loop/FR-10295 a second stop with no edit on the
# same base content holds until the base changes in the files the task names; coding-loop/FR-10296
# status counts the held runs per prerequisite; coding-loop/FR-10297 the no-edit share per hour
# and its orchestrator item.
defmodule Lagrange.Loop.HoldARunOnItsUnreadyPrerequisiteTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, Inbox, Runner, Status, Vitals}
  alias Lagrange.Loop.Store.{Event, Hold}

  @now ~U[2026-12-19 10:05:00Z]

  defp stop(fields),
    do: Map.merge(%{"done" => "nothing", "fragile" => "nothing", "next" => "wait"}, fields)

  defp held(loop) do
    for e <- events(loop, "verdict"), e.data["verdict"] == "held", do: e.data["hold"]
  end

  defp tasks_after_one(line), do: "## 1. Work\n\n- [x] 1.1 First\n- [ ] #{line}\n"

  defp commit_task!(root, id),
    do:
      git!(root, [
        "commit",
        "-q",
        "--allow-empty",
        "-m",
        "c: task #{id}\n\nChange: c\nTask: #{id}"
      ])

  @tag scenario: "coding-loop/FR-10294/S1"
  test "a stop that names its task in waits_on holds, and no run starts until the task is on the base",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks_after_one("2.1 Second")}})
    note = stop(%{"waits_on" => "1.1", "not_done" => "task 1.1 is still not on the branch"})

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{note: note}])

    assert [run] = runs(loop)
    assert {run.task, run.state, run.ask} == {"2.1", :waiting, nil}
    assert held(loop) == ["after:1.1"]
    assert Inbox.items(root) == []

    {_, again} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert ScriptedAgent.requests(again) == []

    commit_task!(root, "1.1")

    {{:ok, :converged, lifted}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert [%{task: "2.1", state: :converged}] = runs(lifted)
  end

  @tag scenario: "coding-loop/FR-10294/S2"
  test "waits_on reads a task id, another change's task and a change name as their waits" do
    read = &Blocked.read(stop(%{"waits_on" => &1}))

    assert %{kind: "waits_on_task", evidence: "waits_on: 6.1"} = read.("6.1")
    assert Blocked.hold(read.("6.1")) == "after:6.1"
    assert Blocked.hold(read.("151#1.5")) == "after:151 1.5"
    assert Blocked.hold(read.("enter-opening-balances")) == "change:enter-opening-balances"
    assert read.("  ") == nil

    blocked = %{"kind" => "product_question", "evidence" => "x"}

    assert %{kind: "product_question"} =
             Blocked.read(stop(%{"waits_on" => "6.1", "blocked" => blocked}))
  end

  @tag scenario: "coding-loop/FR-10295/S1"
  test "a second stop with no edit on the same base content holds until a named file changes",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Enter the balances in `lib/a.ex`"])}})
    note = stop(%{"partial" => true, "not_done" => "None of 1.1's dependencies has landed"})

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], [%{note: note}, %{note: note}])

    [run] = runs(loop)
    assert run.ask =~ "blocked: task 1.1: None of 1.1's dependencies has landed"
    assert held(loop) == []

    Runner.answer(root, String.slice(run.id, 0, 8), "go on",
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )

    assert [hold] = held(loop)
    assert "base:" <> _ = hold
    assert String.ends_with?(hold, " lib/a.ex")
    assert [%{state: :waiting, ask: nil}] = runs(loop)

    {_, again} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert ScriptedAgent.requests(again) == []

    write!(root, "lib/other.ex", "other")
    git!(root, ["add", "."])
    git!(root, ["commit", "-q", "-m", "other"])
    refute Blocked.lifted?(root, "main", "c", hold)

    write!(root, "lib/a.ex", "balances")
    git!(root, ["add", "."])
    git!(root, ["commit", "-q", "-m", "a"])
    assert Blocked.lifted?(root, "main", "c", hold)
  end

  @tag scenario: "coding-loop/FR-10296/S1"
  test "status prints one line per prerequisite with the count of the runs it holds", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}, "d" => %{tasks: tasks(["1.1 One"])}})
    note = stop(%{"waits_on" => "x"})

    {{:ok, :waiting, _}, _} = run_loop(root, ["c"], [%{note: note}])
    {{:ok, :waiting, _}, _} = run_loop(root, ["d"], [%{note: note}])

    report = Status.report(root)

    assert report =~
             ~r/  change x landed: 2 held \((c 1\.1, d 1\.1|d 1\.1, c 1\.1); waits_on_change/

    assert length(Blocked.lines(root)) == 1
  end

  defp turns!(root, edited, at, role \\ "coder") do
    for e <- edited,
        do:
          Ash.Seed.seed!(Event, %{
            repo_root: root,
            kind: "turn",
            data: %{"role" => role, "edited" => e},
            inserted_at: at
          })
  end

  defp vitals_tick(root, now) do
    start = fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end

    seams = [
      load: fn -> 1.0 end,
      cpus: 4,
      seats: fn _root -> %{"heavy_seats" => 1, "held" => []} end,
      history: fn -> [] end,
      runs: fn _root -> [] end
    ]

    tick(root, now: now, start: start, vitals: seams)
  end

  defp no_edit_items(root),
    do: Enum.filter(Inbox.items(root), &(&1.key == "no_edit_turns" and is_nil(&1.closed_at)))

  @tag scenario: "coding-loop/FR-10297/S1"
  test "the vitals record no-edit turns per hour and raise one item past a quarter over 2 h",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    Ash.create!(Hold, %{repo_root: root, target: "all", reason: "quiet", by: "person"},
      action: :place
    )

    at = &DateTime.add(@now, &1 * 60)

    turns!(root, [false, false, false], at.(-180))
    turns!(root, [true, true, true, false], at.(-30))
    vitals_tick(root, @now)
    assert no_edit_items(root) == []

    turns!(root, [false, false, false], at.(20), "reviewer")
    turns!(root, [false], at.(20))
    vitals_tick(root, at.(60))

    assert [item] = no_edit_items(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "2 of 5 coder turns of the last 2 h made no edit"

    turns!(root, [true, true, true, true, true, true], at.(100))
    vitals_tick(root, at.(120))
    assert no_edit_items(root) == []

    assert [
             %{"window" => "2026-12-19T10:00:00Z", "turns" => 4, "no_edit" => 1},
             %{"window" => "2026-12-19T11:00:00Z", "turns" => 1, "no_edit" => 1},
             %{"window" => "2026-12-19T12:00:00Z", "turns" => 6, "no_edit" => 0}
           ] = Vitals.no_edit_hours(root, at.(-60))
  end
end
