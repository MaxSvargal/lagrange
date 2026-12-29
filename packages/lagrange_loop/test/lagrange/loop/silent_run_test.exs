defmodule Lagrange.Loop.SilentRunTest do
  # protects: coding-loop/FR-886 a live loop with no event past silent_after gets one
  # notice for the orchestrator naming its last event, its age and its holds, closed
  # once the loop records an event again.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Hold, Loop}

  defp live!(root) do
    commit = git!(root, ["rev-parse", "HEAD"])

    Ash.create!(
      Loop,
      %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
      action: :start
    )
  end

  defp event!(root, loop, kind, data \\ %{}) do
    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, change: "c", kind: kind, data: data},
      action: :record
    )
  end

  defp dated!(event, at) do
    Lagrange.Loop.Repo.query!("update events set inserted_at = $1 where seq = $2", [at, event.seq])
  end

  defp load_hold! do
    Ash.create!(
      Hold,
      %{
        target: "load:/srv/loops/_loop/turns",
        reason: "waiting: load 44 over 32 cores",
        by: "loop",
        lifts: "itself when the servers have room"
      },
      action: :place
    )
  end

  defp silent(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "silent"))

  defp silent_one!(dir) do
    root = repo!(dir, %{"c" => planned("status: approved\n")})
    loop = live!(root)
    started = event!(root, loop, "task_started")
    load_hold!()
    at = DateTime.add(started.inserted_at, 61 * 60 + 5, :second)

    tick(root, now: at)
    tick(root, now: at)

    {root, loop, at}
  end

  @tag scenario: "coding-loop/FR-886/S1"
  test "coding-loop/FR-886/S1 a silent run is flagged once", %{dir: dir} do
    {root, loop, _at} = silent_one!(dir)

    assert [notice] = silent(root)
    assert notice.addressee == "orchestrator"
    assert notice.key == "silent:#{loop.id}"
    assert notice.reason =~ "task_started"
    assert notice.reason =~ "61 min"
    assert notice.reason =~ "load:/srv/loops/_loop/turns"
  end

  @tag scenario: "coding-loop/FR-886/S2"
  test "coding-loop/FR-886/S2 the notice closes on the next event", %{dir: dir} do
    {root, loop, _at} = silent_one!(dir)
    assert [_notice] = silent(root)

    next = event!(root, loop, "turn_waiting")
    tick(root, now: DateTime.add(next.inserted_at, 60, :second))

    assert silent(root) == []
  end

  @tag scenario: "coding-loop/FR-886/S1"
  test "the last event counts, not the first", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\n")})
    loop = live!(root)
    first = event!(root, loop, "task_started")
    last = event!(root, loop, "turn_waiting")
    at = &DateTime.add(first.inserted_at, &1 * 60, :second)
    dated!(last, at.(90))

    tick(root, now: at.(100))
    assert silent(root) == []

    tick(root, now: at.(152))
    assert [%{reason: reason}] = silent(root)
    assert reason =~ "62 min; last turn_waiting"
  end

  # guards: coding-loop/FR-12303
  @tag scenario: "coding-loop/FR-12303/S1"
  test "a run whose gate waits for a seat is named as waiting, never as silent", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\n")})
    loop = live!(root)
    wait = event!(root, loop, "seat_wait", %{"place" => 3, "reason" => "every seat is busy"})
    at = &DateTime.add(wait.inserted_at, &1 * 60, :second)

    tick(root, now: at.(61))
    assert silent(root) == []
    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "seat_wait"))
    assert item.addressee == "orchestrator"

    assert item.reason =~
             "waits for a check seat for 61 min, queued 3 when it began: every seat is busy"

    taken = event!(root, loop, "seat_taken", %{"seconds" => 3660, "seat" => "4"})
    dated!(taken, at.(61))
    tick(root, now: at.(62))
    assert Enum.filter(Inbox.items(root), &(&1.kind in ["seat_wait", "silent"])) == []
  end
end
