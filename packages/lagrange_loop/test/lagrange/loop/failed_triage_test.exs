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

  @tag scenario: "coding-loop/FR-2068/S1"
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

  defp newest_id(root, change) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(change in &1.changes))
    |> Enum.max_by(& &1.inserted_at, DateTime)
    |> Map.fetch!(:id)
  end
end
