defmodule Lagrange.Loop.BlockedKindTest do
  # protects: the closing note's `blocked` is an object with a kind (coding-loop/FR-778),
  # and the runner holds a wait on a task or a change with no ask while it asks only
  # for a person or a machine, counting every blocked note by kind (coding-loop/FR-779).
  # protects: coding-loop/FR-10182 an escalation naming a harness cause holds, never asks the person.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, Inbox, Prompt, Repo, Status}
  alias Lagrange.Loop.Store.{Event, TaskRun}

  @now ~U[2026-11-10 23:00:00Z]

  defp note(blocked),
    do: %{"done" => "nothing", "fragile" => "nothing", "next" => "wait", "blocked" => blocked}

  defp after_one(lines),
    do: "## 1. Work\n\n- [x] 1.1 First\n" <> Enum.map_join(lines, "", &"- [ ] #{&1}\n")

  @tag scenario: "coding-loop/FR-778/S1"
  test "the schema's blocked is an object of the waits and escalations with kind and evidence required" do
    blocked = Prompt.note_schema()["properties"]["blocked"]

    assert blocked["type"] == "object"

    assert blocked["properties"]["kind"]["enum"] ==
             ~w(waits_on_task waits_on_change data_loss money security tenant_isolation irreversible spec_contradiction product_question)

    assert blocked["required"] == ["kind", "evidence"]
    assert Blocked.kinds() == blocked["properties"]["kind"]["enum"]
  end

  @tag scenario: "coding-loop/FR-778/S2"
  test "a string blocked from an older session reads as kind unclassified, which is refused",
       %{dir: dir} do
    b = Blocked.read(note("waits for change x to land"))
    assert b.kind == "unclassified"
    assert Blocked.ask("1.1", b) == "blocked: task 1.1: waits for change x to land"
    assert {:decide, _} = Blocked.check(b, dir, "c")
  end

  @tag scenario: "coding-loop/FR-779/S1"
  test "a wait on an earlier task is a hold with no ask and no inbox item", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: after_one(["2.1 Second"])}})

    wait = %{
      "kind" => "waits_on_task",
      "on" => "1.1",
      "evidence" => "git -C W log --oneline: no commit of task 1.1"
    }

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{note: note(wait)}])

    [run] = runs(loop)
    assert {run.task, run.state, run.ask} == {"2.1", :waiting, nil}
    assert Inbox.entries(root, []) == []
    assert Inbox.items(root) == []

    assert Status.report(root) =~
             "task c#1.1 ticked on the base: 1 held (c 2.1; waits_on_task: git -C W log --oneline"

    assert [
             %{
               data: %{
                 "verdict" => "held",
                 "hold" => "after:1.1",
                 "blocked_kind" => "waits_on_task"
               }
             }
           ] =
             Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "held"))
  end

  @tag scenario: "coding-loop/FR-779/S1"
  test "a batch of three whose first task waits on a task: one held run, zero asks, no later start",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: after_one(["2.1 Two", "2.2 Three", "2.3 Four"])}})

    wait = %{
      "kind" => "waits_on_task",
      "on" => "1.1",
      "evidence" => "git -C W log --grep 'Task: 1.1': nothing",
      "text" => "task 2.1 needs task 1.1, which has not landed on this branch"
    }

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{note: note(wait)},
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/c.ex" => "c"}}
      ])

    assert [held] = runs(loop)
    assert {held.task, held.state, held.ask} == {"2.1", :waiting, nil}
    assert length(ScriptedAgent.requests(script)) == 1
    assert Inbox.entries(root, []) == []
    assert Enum.all?(runs(loop), &is_nil(&1.ask))

    assert ["2.2", "2.3"] ==
             for(e <- events(loop, "held"), do: e.data["task"])
  end

  @tag scenario: "coding-loop/FR-779/S2"
  test "a wait on another change lifts by itself once its archive is on the base", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    wait = %{
      "kind" => "waits_on_change",
      "on" => "x",
      "evidence" => "openspec list: x in progress"
    }

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{note: note(wait)}])

    [run] = runs(loop)
    assert {run.state, run.ask} == {:waiting, nil}
    assert Status.report(root) =~ "change x landed: 1 held (c 1.1;"
    assert Inbox.entries(root, []) == []
    assert Blocked.lift(root, "main") == []

    archive!(root, "x")

    {{:ok, :converged, again}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert [%{task: "1.1", state: :converged}] = runs(again)
    assert Ash.get!(TaskRun, run.id).ask == "withdrawn: the hold change:x lifted"
    assert Inbox.entries(root, []) == []
  end

  @tag scenario: "coding-loop/FR-779/S2"
  test "a wait on another change lifts once that change's tasks are all ticked on the base",
       %{dir: dir} do
    root = repo!(dir, %{"x" => %{tasks: tasks(["1.1 One"])}})
    refute Blocked.lifted?(root, "main", "c", "change:x")

    write!(root, "openspec/changes/x/tasks.md", "## 1. Work\n\n- [x] 1.1 One\n")
    git!(root, ["commit", "-q", "-am", "x: task 1.1"])
    assert Blocked.lifted?(root, "main", "c", "change:x")
    refute Blocked.lifted?(root, "main", "c", "change:y")
  end

  @waits [
    {"waits_on_task", "keep-coding-while-the-train-proves 1.1",
     "after:keep-coding-while-the-train-proves 1.1"},
    {"waits_on_task",
     "2.1 of keep-people-on-the-specs-and-agents-on-the-code, committed as 9d5804f6d7 on branch loop/keep-people-on...",
     "after:keep-people-on-the-specs-and-agents-on-the-code 2.1"},
    {"waits_on_change",
     "keep-one-train-in-flight (task 1.1, coding-loop/FR-848: Gatehouse.OpenSpec.Land.Flight)",
     "change:keep-one-train-in-flight"},
    {"waits_on_task", "1.3", "after:1.3"}
  ]

  defp task!(root, change, id),
    do:
      git!(root, [
        "commit",
        "-q",
        "--allow-empty",
        "-m",
        "#{change}: task #{id}\n\nChange: #{change}\nTask: #{id}"
      ])

  @tag scenario: "coding-loop/FR-779/S1"
  test "a free-text wait holds on the change and task it names" do
    for {kind, on, hold} <- @waits do
      b = Blocked.read(note(%{"kind" => kind, "on" => on, "evidence" => "git log: nothing"}))
      assert Blocked.hold(b) == hold
    end
  end

  @tag scenario: "coding-loop/FR-779/S2"
  test "a hold, new or stored as free text, lifts once what it names is on the base",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.3 Three"])},
        "keep-coding-while-the-train-proves" => %{tasks: tasks(["1.1 One"])},
        "keep-people-on-the-specs-and-agents-on-the-code" => %{tasks: tasks(["2.1 Two"])},
        "keep-one-train-in-flight" => %{tasks: tasks(["1.1 One"])}
      })

    holds =
      Enum.flat_map(@waits, fn {kind, on, hold} ->
        stored = if kind == "waits_on_task", do: "after:" <> on, else: "change:" <> on
        [stored, hold]
      end)

    task!(root, "c", "1.1")
    task!(root, "c", "2.1")
    assert Enum.filter(holds, &Blocked.lifted?(root, "main", "c", &1)) == []

    task!(root, "keep-coding-while-the-train-proves", "1.1")
    task!(root, "keep-people-on-the-specs-and-agents-on-the-code", "2.1")
    task!(root, "c", "1.3")
    archive!(root, "keep-one-train-in-flight")
    assert Enum.reject(holds, &Blocked.lifted?(root, "main", "c", &1)) == []
  end

  @tag scenario: "coding-loop/FR-779/S3"
  test "an escalation parks with its kind and evidence", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: after_one(["2.1 Second"])}})

    person = %{
      "kind" => "security",
      "text" => "sign in to the provider console",
      "evidence" => "provider login: 401"
    }

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{note: note(person)}])

    [run] = runs(loop)

    assert run.ask ==
             "blocked: task 2.1: security: sign in to the provider console (evidence: provider login: 401)"

    assert [%{data: %{"blocked_kind" => "security"}}] =
             Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "waiting"))
  end

  @tag scenario: "coding-loop/FR-779/S3"
  test "the route reads the kind, not words of the text" do
    b =
      Blocked.read(
        note(%{
          "kind" => "security",
          "text" => "waits on task 1.1",
          "evidence" => "login: 401"
        })
      )

    assert Blocked.hold(b) == nil
    assert Blocked.ask("2.1", b) =~ "security: waits on task 1.1"
  end

  @harness_asks [
    {"product_question", "seat test template not building", "env:seat"},
    {"spec_contradiction", "slot prepare must fetch lagrange 3bd1bf08 into slot deps",
     "env:slot"},
    {"product_question", "compile flags a missed alias", "env:compile"},
    {"security", "the deps hold a leaked key", nil},
    {"product_question", "which currency does the invoice show", nil}
  ]

  @tag scenario: "coding-loop/FR-10182/S1"
  test "an escalation naming a slot, seat, deps, template or compile cause holds as harness" do
    for {kind, text, hold} <- @harness_asks do
      b = Blocked.read(note(%{"kind" => kind, "text" => text, "evidence" => "exit 1"}))
      assert {text, Blocked.hold(b)} == {text, hold}
    end
  end

  @tag scenario: "coding-loop/FR-10182/S1"
  test "a harness ask holds the run with no ask to the person", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: after_one(["2.1 Second"])}})

    harness = %{
      "kind" => "product_question",
      "text" => "seat test template not building",
      "evidence" => "mix test: template missing"
    }

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{note: note(harness)}])

    [run] = runs(loop)
    assert run.ask == nil

    assert [%{data: %{"hold" => "env:seat", "blocked_kind" => "environment"}}] =
             Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "held"))

    assert Enum.filter(Inbox.items(root), &(&1.addressee == "person")) == []
  end

  @tag scenario: "coding-loop/FR-779/S4"
  test "metrics counts blocked notes by kind per day", %{dir: dir} do
    root = repo!(dir, %{})

    for kind <- ["waits_on_task", "waits_on_task", "needs_person", "unclassified"] do
      e =
        Ash.create!(
          Event,
          %{
            repo_root: root,
            kind: "verdict",
            data: %{"verdict" => "waiting", "blocked_kind" => kind}
          },
          action: :record
        )

      Repo.query!("update events set inserted_at = $1 where seq = $2", [
        ~U[2026-11-10 12:00:00Z],
        e.seq
      ])
    end

    stream = Path.join(dir, "verdicts/stream.jsonl")
    assert [day, total] = Status.metrics(root, 1, @now, stream: stream)
    assert day["blocked"] == %{"waits_on_task" => 2, "needs_person" => 1, "unclassified" => 1}
    assert total["blocked"] == day["blocked"]
  end
end
