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

  defp event!(root, loop, kind) do
    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, change: "c", kind: kind, data: %{}},
      action: :record
    )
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
end
