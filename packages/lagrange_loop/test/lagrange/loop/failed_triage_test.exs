defmodule Lagrange.Loop.FailedTriageTest do
  # protects: coding-loop/FR-570 a failed loop is retried for a transient
  # cause after a backoff, or parked with one orchestrator item per change
  # and class.
  @moduledoc """
  On 2026-11-19 the RESHER watch held three changes whose loops had ended
  failed one to two days before, with neither a retry nor an item.
  """
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Loop}
  alias Lagrange.Loop.Worktree

  defp failed!(root, change, events) do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", commit: commit},
        action: :start
      )

    for {kind, data} <- events do
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: change, kind: kind, data: data},
        action: :record
      )
    end

    Ash.update!(loop, %{outcome: :failed}, action: :finish)
  end

  defp branch!(root, change, loop) do
    branch = Worktree.branch(change, String.slice(loop.id, 0, 8))
    git!(root, ["branch", branch, loop.commit])
    branch
  end

  defp wait(decision, id), do: decision.waiting |> List.keyfind(id, 0) |> elem(1)

  defp orchestrator(root),
    do: for(i <- Inbox.items(root), i.kind == "failed", i.addressee == "orchestrator", do: i)

  defp approved(id, meta \\ ""),
    do: {id, planned("status: approved\n" <> meta, %{tasks: tasks(["1.1 First"])})}

  @tag scenario: "coding-loop/FR-570/S1"
  test "a timed-out turn is retried after its backoff", %{dir: dir} do
    root =
      repo!(dir, Map.new([approved("c")]), config: "[health: [failed_retries: 2]]")

    loop = failed!(root, "c", [{"harness_fault", %{"reason" => "turn timed out after 1800 s"}}])
    branch = branch!(root, "c", loop)
    now = DateTime.utc_now()

    first = tick(root, now: now)
    assert first.start == []
    refute_received {:started, _, _, _}
    assert wait(first, "c") =~ "failed (transient); retries at "
    assert wait(first, "c") =~ "(retry 1 of 2)"

    assert tick(root, now: DateTime.add(now, 11 * 60)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => branch}
  end

  @tag scenario: "coding-loop/FR-2143/S1"
  test "an in-progress change whose slot failed to prepare is retried", %{dir: dir} do
    meta = "status: in-progress\n"

    root =
      repo!(dir, %{"c" => planned(meta, %{tasks: "## 1. Work\n\n- [x] 1.1 One\n- [ ] 1.2 Two\n"})})

    failed!(root, "c", [
      {"prepared", %{"source" => "cold", "status" => "failed", "wall_ms" => 320_338}},
      {"loop_ended", %{"outcome" => "failed", "exit" => 20}}
    ])

    now = DateTime.utc_now()
    first = tick(root, now: now)
    assert first.start == []
    assert wait(first, "c") =~ "failed (transient); retries at "

    assert tick(root, now: DateTime.add(now, 11 * 60)).start == [["c"]]
    assert_received {:started, "code", ["c"], _opts}
  end

  @tag scenario: "coding-loop/FR-570/S2"
  test "a crash on merits asks once", %{dir: dir} do
    changes =
      Map.new([
        approved("d"),
        approved("f1", "depends_on: [d]\n"),
        approved("f2", "depends_on: [d]\n")
      ])

    root = repo!(dir, changes)
    failed!(root, "d", [{"crashed", %{"class" => "change", "error" => "boom in d\nstack line"}}])

    for _ <- 1..2 do
      decision = tick(root)
      refute ["d"] in decision.start
      assert wait(decision, "d") =~ "failed (merits); parked, item "
    end

    assert [item] = orchestrator(root)
    assert item.key == "failed:d:merits"
    assert item.change == "d"
    assert item.reason =~ "merits"
    assert item.reason =~ "boom in d"
    refute item.reason =~ "stack line"
    assert item.reason =~ "f1, f2 wait on it"
  end

  @tag scenario: "coding-loop/FR-570/S3"
  test "retries run out and the change is parked", %{dir: dir} do
    root = repo!(dir, Map.new([approved("e")]), config: "[health: [failed_retries: 2]]")
    oom = [{"unit_ended", %{"result" => "oom-kill"}}]
    failed!(root, "e", oom)
    failed!(root, "e", oom)
    newest = failed!(root, "e", oom)

    decision = tick(root, now: DateTime.add(DateTime.utc_now(), 2 * 3600))
    assert decision.start == []
    refute_received {:started, _, _, _}
    assert wait(decision, "e") =~ "failed (transient); parked, item "

    assert [item] = orchestrator(root)
    assert item.key == "failed:e:transient"
    assert item.reason =~ "transient"
    assert item.reason =~ "3 times in a row, 2 of 2 retries used"
    assert item.reason =~ "mix lagrange.loop run e --from #{String.slice(newest.id, 0, 8)}"
  end

  test "a failure of another class closes the item of the first", %{dir: dir} do
    root = repo!(dir, Map.new([approved("g")]), config: "[health: [failed_retries: 0]]")
    failed!(root, "g", [{"harness_fault", %{"reason" => "turn timed out"}}])

    tick(root)
    assert [%{key: "failed:g:transient"}] = orchestrator(root)

    failed!(root, "g", [{"crashed", %{"class" => "change", "error" => "bad"}}])
    tick(root)

    assert for(i <- Inbox.items(root), i.kind == "failed", do: i.key) == [
             "failed:g:" <> newest_id(root, "g")
           ]
  end

  @tag scenario: "coding-loop/FR-1599"
  test "a loop that ended placing its worktree is retried on the next tick, then parked",
       %{dir: dir} do
    root = repo!(dir, Map.new([approved("p")]), config: "[health: [failed_retries: 1]]")

    placed = [
      {"worktree_failed", %{"reason" => "prepare deps.get: fatal", "environment" => "placement"}}
    ]

    loop = failed!(root, "p", placed)
    branch = branch!(root, "p", loop)

    decision = tick(root)
    assert decision.start == [["p"]]
    assert_received {:started, "code", ["p"], opts}
    assert opts[:from] == %{"p" => branch}
    assert orchestrator(root) == []

    for {kind, data} <- placed do
      Ash.create!(
        Event,
        %{loop_id: opts[:loop].id, repo_root: root, change: "p", kind: kind, data: data},
        action: :record
      )
    end

    Ash.update!(opts[:loop], %{outcome: :failed}, action: :finish)
    decision = tick(root)
    assert decision.start == []
    assert wait(decision, "p") =~ "failed (transient); parked, item "
    assert [%{key: "failed:p:transient"}] = orchestrator(root)
  end

  @tag scenario: "coding-loop/FR-570/S4"
  test "a loop that fails at every start stops at the daily ceiling", %{dir: dir} do
    root = repo!(dir, Map.new([approved("f")]), config: "[health: [failed_retries: 2]]")
    crash = [{"crashed", %{"class" => "change", "error" => "boom"}}]
    prepare = [{"prepared", %{"status" => "failed"}}]
    for events <- [crash, prepare, crash, prepare], do: failed!(root, "f", events)
    later = DateTime.add(DateTime.utc_now(), 11 * 60)

    for _ <- 1..2 do
      decision = tick(root, now: later)
      assert decision.start == []

      assert wait(decision, "f") =~
               "started 3 times in 24 hours after a failure, at the ceiling of 3"
    end

    assert [item] = for(i <- Inbox.items(root), i.key == "ceiling:f", do: i)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "started 3 times in 24 hours"

    assert tick(root, now: DateTime.add(DateTime.utc_now(), 25 * 3600)).start == [["f"]]
    assert for(i <- Inbox.items(root), i.key == "ceiling:f", do: i) == []
  end

  @tag scenario: "coding-loop/FR-570/S4"
  test "harness ends do not count toward the daily ceiling", %{dir: dir} do
    crash = [{"crashed", %{"class" => "change", "error" => "boom"}}]

    harness = %{
      "fault" => [{"harness_fault", %{"reason" => "session ended"}}],
      "orphan" => [{"orphaned", %{"harness" => true, "reason" => "no record for 1819 s"}}],
      "reaped" => [{"reaped", %{"harness" => true}}],
      "stopped" => [{"unit_stopped", %{"unit" => "lagrange-loop-8c7214cc"}}],
      "gate" => [{"gate_failed", %{"class" => "harness", "exit" => 75}}]
    }

    root =
      repo!(dir, Map.new(for({c, _} <- harness, do: approved(c))),
        config: "[health: [failed_retries: 2]]"
      )

    for {change, ends} <- harness,
        events <- [crash, ends, crash, ends],
        do: failed!(root, change, events)

    decision = tick(root, now: DateTime.add(DateTime.utc_now(), 11 * 60))
    refute Enum.any?(decision.waiting, fn {_, line} -> line =~ "ceiling of" end)
    assert for(i <- Inbox.items(root), String.starts_with?(i.key, "ceiling:"), do: i) == []
  end

  test "a change whose last three loops lapsed starts on the next tick once its base moved",
       %{dir: dir} do
    root = repo!(dir, Map.new([approved("k")]))

    lapse = [
      {"orphaned",
       %{
         "owner" => "lagrange-loop-1a2b3c4d",
         "holder" => "lagrange-loop-1a2b3c4d",
         "renewed_at" => "2026-12-08T03:10:00Z",
         "reason" => "lease lapsed"
       }}
    ]

    for _ <- 1..2, do: failed!(root, "k", lapse)
    branch = branch!(root, "k", failed!(root, "k", lapse))

    first = tick(root)
    assert first.start == []
    assert wait(first, "k") =~ "the host or its build ended it"

    move!(root)
    assert tick(root).start == [["k"]]
    assert_received {:started, "code", ["k"], opts}
    assert opts[:from] == %{"k" => branch}
    assert for(i <- Inbox.items(root), i.kind in ["orphaned", "crashed", "failed"], do: i) == []
  end

  test "a change whose loop failed on its code twice gets an ask", %{dir: dir} do
    root = repo!(dir, Map.new([approved("x")]))
    crash = [{"crashed", %{"class" => "change", "error" => "FunctionClauseError in X.y/1"}}]
    for _ <- 1..2, do: failed!(root, "x", crash)

    decision = tick(root)
    assert decision.start == []
    assert wait(decision, "x") =~ "failed (merits); parked, item "
    assert [%{key: "failed:x:merits", change: "x"}] = orchestrator(root)
  end

  test "a transient change past its retries starts again once its base moves", %{dir: dir} do
    root = repo!(dir, Map.new([approved("e")]), config: "[health: [failed_retries: 2]]")
    oom = [{"unit_ended", %{"result" => "oom-kill"}}]
    for _ <- 1..3, do: failed!(root, "e", oom)
    later = DateTime.add(DateTime.utc_now(), 2 * 3600)

    assert tick(root, now: later).start == []
    assert [%{key: "failed:e:transient"}] = orchestrator(root)

    move!(root)
    assert tick(root, now: later).start == [["e"]]
    assert orchestrator(root) == []
  end

  test "a change past its platform crashes starts again once its base moves", %{dir: dir} do
    root = repo!(dir, Map.new([approved("p")]))

    crash = [
      {"crashed",
       %{"class" => "platform", "identity" => "a", "error" => "UndefinedFunctionError"}}
    ]

    for _ <- 1..3, do: failed!(root, "p", crash)

    assert tick(root, identity: "a").start == []
    assert [_] = for(i <- Inbox.items(root), i.kind == "crashed", do: i)

    move!(root)
    assert tick(root, identity: "a").start == [["p"]]
    assert for(i <- Inbox.items(root), i.kind == "crashed", do: i) == []
  end

  @tag scenario: "coding-loop/FR-570/S5"
  test "a change past its retries comes back on a moved base", %{dir: dir} do
    root =
      repo!(dir, Map.new([approved("h"), approved("s")]),
        config: "[health: [failed_retries: 2, stall_retries: 2]]"
      )

    crash = [{"crashed", %{"class" => "change", "error" => "boom"}}]
    for _ <- 1..2, do: failed!(root, "h", crash)
    h = failed!(root, "h", crash)
    for _ <- 1..2, do: stalled!(root, "s")
    s = stalled!(root, "s")
    h_branch = branch!(root, "h", h)
    s_branch = branch!(root, "s", s)
    later = DateTime.add(DateTime.utc_now(), 3600)

    assert tick(root, now: later).start == []
    refute_received {:started, _, _, _}
    persons = for i <- Inbox.items(root), i.addressee == "person", do: i.change
    assert Enum.sort(persons) == ["h", "s"]

    move!(root)
    decision = tick(root, now: later)
    assert Enum.sort(decision.start) == [["h"], ["s"]]
    assert_received {:started, "code", ["h"], h_opts}
    assert_received {:started, "code", ["s"], s_opts}
    assert h_opts[:from] == %{"h" => h_branch}
    assert s_opts[:from] == %{"s" => s_branch}
    assert for(e <- Ash.read!(Event), e.kind == "handed_back", do: e) == []
  end

  defp stalled!(root, change) do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", commit: commit},
        action: :start
      )

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: change,
        kind: "verdict",
        data: %{"task" => "1.1", "verdict" => "stalled", "reason" => "gate red", "base" => commit}
      },
      action: :record
    )

    Ash.update!(loop, %{outcome: :stalled}, action: :finish)
  end

  defp move!(root) do
    write!(root, "base.txt", "moved\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move the base"])
  end

  defp newest_id(root, change) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(change in &1.changes))
    |> Enum.max_by(& &1.inserted_at, DateTime)
    |> Map.fetch!(:id)
  end
end
