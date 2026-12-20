defmodule Lagrange.Loop.SettleTest do
  # protects: the runner settles each process class of ask itself on a
  # tick, once, with a settled event, and leaves product and escalation
  # asks to their addressee.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Blocked, Decide, Delivery, Inbox, Settle}
  alias Lagrange.Loop.Store.{Event, Item, Loop, LoopMove, TaskRun}

  @tasks tasks(["1.1 Write the reader {tokens: 1000}", "1.2 Build the writer. Then wire it in"])

  defp root!(dir, extra \\ %{}), do: repo!(dir, Map.merge(%{"c" => %{tasks: @tasks}}, extra))

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])

  defp later, do: DateTime.add(DateTime.utc_now(), 3600, :second)

  defp settle(root, config \\ []), do: Settle.tick(root, head(root), config, now: later())

  defp parked!(root, task, ask, opts \\ []) do
    change = opts[:change] || "c"
    loop = opts[:loop] || parked_loop!(root, change)

    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: task,
          branch: opts[:branch] || "loop/#{change}/x"
        },
        action: :start
      )

    Ash.update!(run, %{ask: ask, kind: opts[:kind]}, action: :park)
  end

  defp settled(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "settled")
    |> Ash.read!()
    |> Enum.map(&{&1.data["class"], &1.data["action"]})
  end

  defp answer(root, run) do
    Enum.find_value(Delivery.recorded(root), fn {r, item} -> r.id == run.id && item.decision end)
  end

  defp commit_task!(root, branch, task) do
    git!(root, ["checkout", "-q", "-B", branch])
    write!(root, "lib/t#{String.replace(task, ".", "_")}.ex", "# #{task}\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Task #{task}\n\nChange: c\nTask: #{task}"])
    sha = head(root)
    git!(root, ["checkout", "-q", "main"])
    sha
  end

  @base "the base main moved and conflicts with branch loop/c/x in: "

  @tag scenario: "coding-loop/FR-1927/S1"
  test "coding-loop/FR-1927/S1 a settled ask records one event and is not settled again; a fresh ask waits",
       %{dir: dir} do
    root = root!(dir)
    run = parked!(root, "1.2", "blocked: task 1.2: Let the runner's check judge this tree")

    assert Settle.tick(root, head(root), [], now: DateTime.utc_now()) == []
    assert [%{run: id, class: "not_a_blocker", action: :answer}] = settle(root)
    assert id == run.id
    assert settle(root) == []
    assert settled(root) == [{"not_a_blocker", "answer"}]
    assert answer(root, run) =~ "this is not a blocker"
  end

  @tag scenario: "coding-loop/FR-1927/S2"
  test "coding-loop/FR-1927/S2 a product question and a change request stay for their addressee",
       %{dir: dir} do
    root = root!(dir)
    asked = parked!(root, "1.1", "which lot does the writer read?")
    scr = parked!(root, "1.2", "change request filed: openspec/changes/c/scr/001-x.md")

    assert settle(root) == []
    assert Ash.get!(TaskRun, asked.id).ask == asked.ask
    assert Decide.addressee(root, scr) == "person"
  end

  @tag scenario: "coding-loop/FR-1928/S1"
  test "coding-loop/FR-1928/S1 an ask of a ticked task, a gone task or a gone change is withdrawn",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: "## 1. Work\n\n- [x] 1.1 Done\n- [ ] 1.2 Open\n"}
      })

    ticked = parked!(root, "1.1", "blocked: task 1.1: which lot?")
    gone_task = parked!(root, "3.1", "which lot?")
    gone = parked!(root, "1.1", "which lot?", change: "dropped")
    live = parked!(root, "1.2", "which lot?")

    assert [_, _, _] = settle(root)

    for run <- [ticked, gone_task, gone] do
      assert %{state: :failed, ask: "withdrawn: settled: " <> _} = Ash.get!(TaskRun, run.id)
    end

    assert Ash.get!(TaskRun, live.id).state == :waiting
    assert Enum.uniq(settled(root)) == [{"stale", "close"}]
  end

  test "an ask of a change open only on its loop's own base is judged there, not closed",
       %{dir: dir} do
    root = root!(dir)
    git!(root, ["checkout", "-q", "-b", "intake/i"])
    write!(root, "openspec/changes/i/tasks.md", "## 1. Work\n\n- [ ] 1.1 Open\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Intake i"])
    git!(root, ["checkout", "-q", "main"])

    {:ok, loop} =
      Loop
      |> Ash.create!(%{repo_root: root, changes: ["i"], base: "intake/i", kind: "code"},
        action: :start
      )
      |> LoopMove.park()

    run = parked!(root, "1.1", "which lot?", change: "i", loop: loop)

    settle(root)

    assert %{state: :waiting, ask: "which lot?"} = Ash.get!(TaskRun, run.id)
    refute Enum.any?(settled(root), &match?({"stale", _}, &1))
  end

  # protects: coding-loop/FR-2045 a `- [~]` task is open, at any indent.
  @tag scenario: "coding-loop/FR-2045/S1"
  test "coding-loop/FR-2045/S1 an ask on an in-progress task is not closed as stale",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: "## 1. Work\n\n- [x] 1.1 Done\n- [~] 2.1 In progress\n"}})
    run = parked!(root, "2.1", "which lot?")

    settle(root)

    assert %{state: :waiting, ask: "which lot?"} = Ash.get!(TaskRun, run.id)
    refute Enum.any?(settled(root), &match?({"stale", _}, &1))
  end

  @tag scenario: "coding-loop/FR-1928/S2"
  test "coding-loop/FR-1928/S2 the watch's tick withdraws a stale ask", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: "## 1. Work\n\n- [x] 1.1 Done\n- [ ] 1.2 Open\n"}})
    run = parked!(root, "1.1", "which lot?")

    tick(root, settle_now: later())

    assert %{state: :failed, ask: "withdrawn: settled: task 1.1 of c is ticked" <> _} =
             Ash.get!(TaskRun, run.id)
  end

  @tag scenario: "coding-loop/FR-1929/S1"
  test "coding-loop/FR-1929/S1 a base conflict in derived files is retried once, then merged by the coder under base_moved: :merge",
       %{dir: dir} do
    root = root!(dir)

    first =
      parked!(
        root,
        "1.1",
        @base <> "mix.lock, priv/gettext/ru/LC_MESSAGES/ui.po; merge main into the branch"
      )

    assert [%{class: "base_derived", action: :retry}] = settle(root)
    assert %{state: :failed, ask: "withdrawn: retried: " <> _} = Ash.get!(TaskRun, first.id)

    again = parked!(root, "1.1", first.ask)
    assert settle(root) == []

    assert [%{class: "base_conflict", action: :answer}] =
             settle(root, standing: [base_moved: :merge])

    assert answer(root, again) =~ "merge main (the ref, not a sha) into loop/c/x"
  end

  @tag scenario: "coding-loop/FR-1929/S2"
  test "coding-loop/FR-1929/S2 a base conflict in code goes to the coder only under base_moved: :merge",
       %{dir: dir} do
    root = root!(dir)
    run = parked!(root, "1.1", @base <> "lib/app.ex, mix.lock; merge main into the branch")

    assert settle(root, standing: [base_moved: :ask]) == []
    assert [%{class: "base_conflict"}] = settle(root, standing: [base_moved: :merge])
    assert answer(root, run) =~ "resolve lib/app.ex, mix.lock"
  end

  @tag scenario: "coding-loop/FR-1929/S2"
  test "coding-loop/FR-1929/S2 a run answered with a merge twice waits for its addressee",
       %{dir: dir} do
    root = root!(dir)
    run = parked!(root, "1.1", @base <> "lib/app.ex; merge main into the branch")

    for _ <- 1..2 do
      Ash.create!(
        Event,
        %{
          loop_id: run.loop_id,
          task_run_id: run.id,
          repo_root: root,
          change: run.change,
          task: run.task,
          kind: "settled",
          data: %{"run" => run.id, "class" => "base_conflict", "action" => "answer"}
        },
        action: :record
      )
    end

    assert settle(root, standing: [base_moved: :merge]) == []
    assert Ash.get!(TaskRun, run.id).state == :waiting
  end

  @refused "the repository's hook refused the task commit of 1.1:\n  nothing is staged; stage the task's files and its tick in tasks.md\n"

  defp refused(ref),
    do:
      @refused <>
        "The checked tree is kept at #{ref}. Answer `subject: TEXT` to commit it with that subject, or say what to change and the coder resumes."

  @tag scenario: "coding-loop/FR-1930/S1"
  test "coding-loop/FR-1930/S1 nothing staged: a task already on its branch closes, a kept diff commits, an empty turn resumes",
       %{dir: dir} do
    root = root!(dir)
    commit_task!(root, "loop/c/done", "1.1")
    done = parked!(root, "1.1", refused("refs/loop/a/1.1"), branch: "loop/c/done")

    git!(root, ["checkout", "-q", "-B", "loop/c/kept"])
    write!(root, "lib/reader.ex", "# reader\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "kept"])
    git!(root, ["update-ref", "refs/loop/b/1.1", "HEAD"])
    git!(root, ["commit", "-q", "--allow-empty", "-m", "empty"])
    git!(root, ["update-ref", "refs/loop/c/1.2", "HEAD"])
    git!(root, ["checkout", "-q", "main"])

    kept = parked!(root, "1.1", refused("refs/loop/b/1.1"), change: "c", branch: "loop/c/kept")
    empty = parked!(root, "1.2", refused("refs/loop/c/1.2"), branch: "loop/c/kept")

    assert [_, _, _] = settle(root)

    assert %{state: :failed, ask: "withdrawn: settled: task 1.1 is already committed" <> _} =
             Ash.get!(TaskRun, done.id)

    assert answer(root, kept) == "subject: Write the reader"
    assert answer(root, empty) =~ "nothing was staged because the turn left no change"
  end

  @tag scenario: "coding-loop/FR-1930/S2"
  test "coding-loop/FR-1930/S2 a hook's findings resume the coder once, then go to the person",
       %{dir: dir} do
    root = root!(dir)

    ask =
      "the repository's hook refused the task commit of 1.1:\n  credo: lib/app.ex:1 a finding\nThe checked tree is kept at refs/loop/a/1.1."

    first = parked!(root, "1.1", ask)

    assert [%{class: "hook_findings", action: :answer}] = settle(root)
    assert answer(root, first) =~ "the hook's findings above are this task's to fix"

    Ash.update!(Ash.get!(TaskRun, first.id), %{ask: "withdrawn: answered"}, action: :fault)
    again = parked!(root, "1.1", ask)
    assert [%{class: "hook_findings", action: :escalate}] = settle(root)
    assert Decide.addressee(root, again) == "person"
  end

  @tag scenario: "coding-loop/FR-1930/S3"
  test "coding-loop/FR-1930/S3 a harness fault is retried once, then alerts naming the harness, once",
       %{dir: dir} do
    root = root!(dir)

    ask =
      "the gate failed and named no step, a harness fault (harness): its log /tmp/g.log, its last lines:\nx"

    first = parked!(root, "1.1", ask)

    assert [%{class: "harness", action: :retry}] = settle(root)
    assert %{state: :failed} = Ash.get!(TaskRun, first.id)

    again = parked!(root, "1.1", ask)
    assert [%{class: "harness", action: :alert}] = settle(root)
    assert settle(root) == []
    assert Ash.get!(TaskRun, again.id).state == :waiting

    assert [%{kind: "alert", reason: reason}] =
             for(i <- Inbox.rows(root), i.key == "settle:harness:c:1.1", do: i)

    assert reason =~ "/tmp/g.log"
  end

  @tag scenario: "coding-loop/FR-1930/S4"
  test "coding-loop/FR-1930/S4 a run the machine parked is left to the machine-park retry",
       %{dir: dir} do
    root = root!(dir)

    parked!(root, "1.1", "the gate failed and named no step, a harness fault (harness)",
      kind: "harness"
    )

    assert settle(root) == []
  end

  defp probe(answer) do
    test = self()

    fn ->
      send(test, :probed)
      answer
    end
  end

  @tag scenario: "coding-loop/FR-013/S6"
  test "coding-loop/FR-013/S6 a run a limit refusal parked is retried once a probe is accepted, not before",
       %{dir: dir} do
    root = root!(dir)

    run =
      parked!(root, "1.1", Settle.limit_ask("every account is held until 2026-11-29T18:00:00Z"))

    assert Settle.tick(root, head(root), [], now: later(), probe: probe(false)) == []
    assert_received :probed
    assert Ash.get!(TaskRun, run.id).state == :waiting

    assert [%{class: "limit", action: :retry}] =
             Settle.tick(root, head(root), [], now: later(), probe: probe(true))

    assert %{state: :failed} = Ash.get!(TaskRun, run.id)
    assert settled(root) == [{"limit", "retry"}]
  end

  @tag scenario: "coding-loop/FR-013/S6"
  test "coding-loop/FR-013/S6 no probe runs while no run waits on a limit refusal", %{dir: dir} do
    root = root!(dir)
    parked!(root, "1.2", "which lot does the writer read?")

    assert Settle.tick(root, head(root), [], now: later(), probe: probe(true)) == []
    refute_received :probed
  end

  @tag scenario: "coding-loop/FR-1931/S1"
  test "coding-loop/FR-1931/S1 a block on an earlier open task becomes a hold that lifts when the task lands",
       %{dir: dir} do
    root = root!(dir)
    run = parked!(root, "1.2", "blocked: task 1.2: Task 1.1 has not landed on this branch")

    assert [%{class: "waits_on_task", action: :hold}] = settle(root)
    assert %{state: :waiting, ask: nil} = Ash.get!(TaskRun, run.id)
    assert [{%{id: id}, %{"hold" => "after:1.1"}}] = Blocked.held(root)
    assert id == run.id
    assert Inbox.entries(root, []) |> Enum.filter(&(&1.kind == "ask")) == []

    sha = commit_task!(root, "main", "1.1")
    assert [%{id: ^id, ask: "withdrawn: the hold after:1.1 lifted"}] = Blocked.lift(root, sha)
  end

  @tag scenario: "coding-loop/FR-1931/S2"
  test "coding-loop/FR-1931/S2 a block on another open change holds on that change", %{dir: dir} do
    root = root!(dir, %{"other-change" => %{tasks: tasks(["1.1 Other"])}})
    parked!(root, "1.1", "blocked: task 1.1: it needs other-change on main first")

    assert [%{class: "waits_on_change", action: :hold}] = settle(root)
    assert [{_run, %{"hold" => "change:other-change"}}] = Blocked.held(root)
  end

  @tag scenario: "coding-loop/FR-1931/S3"
  test "coding-loop/FR-1931/S3 over budget splits, a spec gap and a person's step escalate, an unclassified block asks for its kind once",
       %{dir: dir} do
    root = root!(dir)

    budget =
      parked!(
        root,
        "1.1",
        "blocked: task 1.1: The merge commit cannot finish inside my tool limits"
      )

    gap =
      parked!(root, "1.2", "blocked: task 1.2: Scenario S4 contradicts the living scenario S2")

    assert [%{class: "over_budget"}, %{class: "spec_gap", action: :escalate}] = settle(root)
    assert answer(root, budget) =~ "split: split the rest of task 1.1"
    assert Decide.addressee(root, gap) == "person"

    root2 = root!(Path.join(dir, "two"))

    person =
      parked!(root2, "1.1", "blocked: task 1.1: a person must converge the loop host first")

    odd = parked!(root2, "1.2", "blocked: task 1.2: the reader misbehaves")

    assert [
             %{class: "needs_person", action: :escalate},
             %{class: "unclassified", action: :answer}
           ] =
             settle(root2)

    assert Decide.addressee(root2, person) == "person"
    assert answer(root2, odd) =~ "name the block in your closing note"

    Ash.update!(Ash.get!(TaskRun, odd.id), %{ask: "withdrawn: answered"}, action: :fault)
    again = parked!(root2, "1.2", odd.ask)
    assert [%{class: "unclassified", action: :escalate}] = settle(root2)
    assert Decide.addressee(root2, again) == "person"
  end

  @tag scenario: "coding-loop/FR-1932/S1"
  test "coding-loop/FR-1932/S1 an item of a gone change, the ask item of an ended run and an expired notice close; a fresh one stays",
       %{dir: dir} do
    root = root!(dir)

    wait =
      Inbox.open(root, %{
        kind: "wait",
        addressee: "orchestrator",
        change: "dropped",
        reason: "waiting on x",
        key: "wait:dropped:1"
      })

    run = parked!(root, "1.1", "which lot?")

    ask =
      Ash.create!(
        Item,
        %{
          repo_root: root,
          kind: "ask",
          addressee: "orchestrator",
          change: "c",
          task: "1.1",
          reason: run.ask,
          target: "ask:" <> run.id
        },
        action: :hold
      )

    expired =
      Inbox.open(root, %{
        kind: "notice",
        addressee: "orchestrator",
        change: "c",
        reason: "the account dev2 is not signed in; its turns move on until 2026-01-01T00:00:00Z",
        key: "n:old"
      })

    live =
      Inbox.open(root, %{
        kind: "notice",
        addressee: "orchestrator",
        change: "c",
        reason: "n",
        key: "n:c"
      })

    assert Settle.close_stale(root, ["c"], DateTime.utc_now()) == []
    Ash.update!(run, %{ask: "withdrawn: x"}, action: :fault)

    closed = Settle.close_stale(root, ["c"], later())
    assert Enum.sort(Enum.map(closed, & &1.id)) == Enum.sort([wait.id, ask.id, expired.id])
    assert Ash.get!(Item, live.id).closed_at == nil
  end

  @by [by: :orchestrator, person: "runner", surface: "runner", session: nil]

  @faults [
    {"1.1",
     "blocked: task 1.1: needs_person: cp deps/ash/priv/x: EPERM (not owner); the deps owner must fix it"},
    {"1.2", "blocked: task 1.2: needs_person: mix test: ENOSPC, no space left on device"}
  ]

  # On 178 on 2026-12-18 runs 63d6a7cc, 07ed68de and a2b53b4f asked the person over
  # a "not owner" copy into a slot's deps/, which the needs_person class matched on "owner".
  @tag scenario: "coding-loop/FR-10195/S1"
  test "a machine fault is retried on a fresh slot, then alerts the orchestrator, never the person",
       %{dir: dir} do
    root = root!(dir)
    for {task, ask} <- @faults, do: parked!(root, task, ask)

    assert [%{class: "environment", action: :retry}, %{class: "environment", action: :retry}] =
             settle(root)

    for _ <- 2..Blocked.env_limit() do
      parked!(root, "1.1", elem(hd(@faults), 1))
      assert [%{class: "environment", action: :retry}] = settle(root)
    end

    last = parked!(root, "1.1", elem(hd(@faults), 1))
    assert [%{class: "environment", action: :alert}] = settle(root)
    assert Ash.get!(TaskRun, last.id).state == :waiting
    assert Decide.addressee(root, last) == "orchestrator"
    assert [%{addressee: "orchestrator"}] = for(i <- Inbox.rows(root), i.kind == "alert", do: i)
    assert Enum.filter(Inbox.rows(root), &(&1.addressee == "person")) == []
  end

  @tag scenario: "coding-loop/FR-10195/S1"
  test "a missing tool and a seat template failure are machine faults; a product question is not" do
    assert Blocked.env_fault("sh: 1: rebar3: command not found") == "tool"
    assert Blocked.env_fault("the seat template failed to build: exit 2") == "template"
    assert Blocked.env_fault("which owner of the invoice signs it?") == nil
  end

  @test_db [
    "Neither the focused tests nor the fault injection can run until the user's rootless " <>
      "docker daemon is started on this host.",
    "blocked: task 2.1: missing_machine: docker daemon for user dev3bel (evidence: mix " <>
      "lagrange.focus packages/lagrange_resource/test/lagrange/resource/matrix_read_test.exs)",
    "blocked: task 1.3: missing_machine: Someone needs to refresh the slot's mdex deps, or " <>
      "provide a docker or PostgreSQL test host, before any focused run"
  ]

  @tag scenario: "coding-loop/FR-10195/S2"
  test "a missing docker daemon or test database is the machine's, never the person's", %{
    dir: dir
  } do
    root = root!(dir, %{"c" => %{tasks: tasks(["1.1 A", "1.2 B", "1.3 C"])}})

    for {ask, i} <- Enum.with_index(@test_db, 1) do
      assert Blocked.env_fault(ask) == "test_db", ask
      parked!(root, "1.#{i}", ask)
    end

    assert [_, _, _] = actions = settle(root)
    assert Enum.all?(actions, &match?(%{class: "environment", action: :retry}, &1))
    assert Enum.filter(Inbox.rows(root), &(&1.addressee == "person")) == []

    note = %{kind: "product_question", on: nil, evidence: "mix test", text: hd(@test_db)}
    assert Blocked.hold(note) == "env:test_db"
    assert Blocked.env_fault("which PostgreSQL column holds the invoice total?") == nil
  end

  @tag scenario: "coding-loop/FR-10197/S1"
  test "a machine ask already escalated to the person is the runner's and the orchestrator's",
       %{dir: dir} do
    root = root!(dir)
    {task, ask} = hd(@faults)
    run = parked!(root, task, ask)
    assert {:ok, _} = Decide.escalate(root, {:run, run.id}, @by)
    assert Decide.addressee(root, run) == "person"

    assert {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "resume", @by)

    retried = parked!(root, task, ask)
    assert {:ok, _} = Decide.escalate(root, {:run, retried.id}, @by)
    assert [%{class: "environment", action: :retry}] = settle(root)
    assert %{state: :failed} = Ash.get!(TaskRun, retried.id)

    asked = parked!(root, "1.2", "which lot does the writer read?")
    assert {:ok, _} = Decide.escalate(root, {:run, asked.id}, @by)
    assert {:error, refused} = Decide.decide(root, {:run, asked.id}, "lot 2", @by)
    assert refused =~ "addressed to the person"
  end

  # On 178 on 2026-12-18 the limit asks of product 153 stayed after the limit ended:
  # their items were escalated to the person, which the runner's settle skipped.
  @tag scenario: "coding-loop/FR-10197/S2"
  test "a limit ask escalated to the person is retried once a probe is accepted", %{dir: dir} do
    root = root!(dir)

    run =
      parked!(root, "1.1", Settle.limit_ask("every account is held until 2026-12-18T09:00:00Z"))

    assert {:ok, _} = Decide.escalate(root, {:run, run.id}, @by)

    assert [%{class: "limit", action: :retry}] =
             Settle.tick(root, head(root), [], now: later(), probe: probe(true))

    assert %{state: :failed} = Ash.get!(TaskRun, run.id)
  end
end
