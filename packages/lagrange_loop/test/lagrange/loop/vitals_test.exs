# protects: coding-loop/FR-2039 the watch writes one vitals entry per window, with no model call
defmodule Lagrange.Loop.VitalsTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.{Hold, LedgerEntry, Setting}

  @now ~U[2026-12-05 10:05:00Z]

  defp seams do
    [
      load: fn -> 4.0 end,
      cpus: 10,
      seats: fn _root -> %{"heavy_seats" => 3, "held" => [%{"id" => "t1"}]} end,
      history: fn -> [] end,
      runs: fn _root -> [] end
    ]
  end

  defp quiet_tick(root, now) do
    start = fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end
    tick(root, now: now, start: start, vitals: seams())
  end

  defp decision!(root, key) do
    Ash.Seed.seed!(LedgerEntry, %{
      repo_root: root,
      kind: "decision",
      key: key,
      text: "started",
      person: "orchestrator",
      data: %{"actor" => "orchestrator", "command" => "start", "class" => "load"},
      inserted_at: DateTime.add(@now, -3600)
    })
  end

  defp fixture(dir) do
    root =
      repo!(dir, %{
        "a-change" => planned(),
        "b-change" => planned(),
        "c-change" => planned()
      })

    Ash.create!(Hold, %{repo_root: root, target: "all", reason: "quiet", by: "person"},
      action: :place
    )

    Ash.create!(Setting, %{key: "turns", value: "1"}, action: :put)
    decision!(root, "lane:one")
    decision!(root, "lane:two")
    root
  end

  @tag scenario: "coding-loop/FR-2039/S2"
  test "coding-loop/FR-2039/S2 a quiet window still gets one entry, with no model call", %{
    dir: dir
  } do
    root = fixture(dir)

    quiet_tick(root, @now)
    quiet_tick(root, DateTime.add(@now, 20 * 60))

    assert [entry] = Orchestrator.list(root, kind: "vitals")
    assert entry.key == "vitals:2026-12-05T10:00:00Z"
    assert entry.person == "watch"
    assert entry.state == nil
    assert String.length(entry.text) <= 280

    data = entry.data
    assert data["load_per_core"] == 0.4
    assert data["free_seats"] == 2
    assert data["lane_cap"] == 1
    assert data["free_lanes"] == 1
    assert [%{"command" => "start", "subject" => "lane", "count" => 2}] = data["repeats"]
    assert [runnable] = data["runnable"]
    assert runnable in ["a-change", "b-change", "c-change"]

    quiet_tick(root, DateTime.add(@now, 60 * 60))

    assert ["vitals:2026-12-05T10:00:00Z", "vitals:2026-12-05T11:00:00Z"] =
             root |> Orchestrator.list(kind: "vitals") |> Enum.map(& &1.key) |> Enum.sort()
  end

  test "a vitals entry is never edited", %{dir: dir} do
    root = fixture(dir)
    quiet_tick(root, @now)
    [entry] = Orchestrator.list(root, kind: "vitals")

    assert {:error, reason} =
             Orchestrator.put(root, "vitals", entry.key, "edited", rev: :current)

    assert reason =~ "unchangeable"
  end
end
