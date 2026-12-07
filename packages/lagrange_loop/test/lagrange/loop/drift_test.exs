# protects: coding-loop/FR-2054 the watch checks the work against the strategy once per window and holds nothing
defmodule Lagrange.Loop.DriftTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Digest, Inbox, Orchestrator, Strategy}
  alias Lagrange.Loop.Store.{Hold, LedgerEntry, Setting}

  @now ~U[2026-12-05 10:05:00Z]
  @linked "status: approved\nmetric: time_to_green_minutes lower\n"

  defp seams(reader) do
    [
      load: fn -> 4.0 end,
      cpus: 10,
      seats: fn _root -> %{"heavy_seats" => 3, "held" => []} end,
      history: fn -> [] end,
      runs: fn _root -> [] end,
      claims: fn _root -> %{} end,
      goal_read: reader
    ]
  end

  defp window(root, n, reader) do
    start = fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end
    tick(root, now: at(n), start: start, vitals: seams(reader))
  end

  defp at(n), do: DateTime.add(@now, n * 3600)

  defp fixture(dir, goals) do
    changes =
      for {name, meta} <- [
            {"a-change", @linked},
            {"b-change", @linked},
            {"c-change", @linked},
            {"d-change", "status: approved\n"},
            {"e-change", "status: approved\n"},
            {"f-change", "status: approved\n"}
          ],
          into: %{},
          do: {name, planned(meta)}

    root = repo!(dir, changes)

    Ash.create!(Hold, %{repo_root: root, target: "all", reason: "quiet", by: "person"},
      action: :place
    )

    Ash.create!(Setting, %{key: "turns", value: "1"}, action: :put)

    {:ok, _} =
      Strategy.set(root, "ann", %{
        "goals" => goals,
        "priority" => ["resher/growth"],
        "bets" => [],
        "read" => ["time_to_green_minutes 190 on 2026-12-05"]
      })

    root
  end

  defp goal(id, metric, source),
    do: %{
      "id" => id,
      "metric" => metric,
      "target" => "<= 120",
      "date" => "2026-12-15",
      "source" => source
    }

  defp drift(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "drift"))

  defp holds(root),
    do: Enum.reject(Ash.read!(Hold), &(&1.repo_root != root or &1.reason == "quiet"))

  defp digest(root, dir) do
    Digest.read(root,
      now: at(0),
      claims: fn _ -> %{} end,
      checkin: [state_dir: Path.join(dir, "state"), load: fn -> 4.0 end, cpus: 10]
    )
  end

  @tag scenario: "coding-loop/FR-2054/S1"
  test "coding-loop/FR-2054/S1 work drifts from the goals", %{dir: dir} do
    root =
      fixture(dir, [goal("green", "time_to_green_minutes", "vitals:time_to_green_minutes")])

    window(root, 0, fn _source, _goal -> {:ok, 100} end)

    assert [entry] = Orchestrator.list(root, kind: "vitals")
    assert entry.data["drift"]["changes"] == 6
    assert entry.data["drift"]["share"] == "1/2"
    assert entry.data["drift"]["unlinked_changes"] == ~w(d-change e-change f-change)

    assert digest(root, dir)["drift"]["figures"]["share"] == "1/2"
    assert Digest.format(digest(root, dir)) =~ "unlinked 1/2"

    assert [item] = drift(root)
    assert item.key == "drift:unlinked"
    assert item.addressee == "orchestrator"
    assert item.reason =~ "unlinked share 1/2"
    assert holds(root) == []
  end

  @tag scenario: "coding-loop/FR-2054/S2"
  test "coding-loop/FR-2054/S2 drift with no correction reaches the operator", %{dir: dir} do
    root =
      fixture(dir, [
        goal("green", "time_to_green_minutes", "vitals:time_to_green_minutes"),
        goal("docs", "d_change_minutes", "vitals:d"),
        goal("e", "e_change_minutes", "vitals:e"),
        goal("f", "f_change_minutes", "vitals:f")
      ])

    reader = fn
      "vitals:time_to_green_minutes", _ -> {:ok, 190}
      _source, _ -> {:ok, 60}
    end

    window(root, 0, reader)
    assert Enum.filter(drift(root), &(&1.key == "drift:green")) == []

    window(root, 1, reader)
    assert [item] = Enum.filter(drift(root), &(&1.key == "drift:green"))
    assert item.addressee == "orchestrator"

    Ash.Seed.seed!(LedgerEntry, %{
      repo_root: root,
      kind: "plan",
      key: "plan:green",
      text: "start the prepush split first",
      state: "waiting",
      person: "orchestrator",
      data: %{"due" => DateTime.to_iso8601(at(5)), "target" => "bridge:split"},
      inserted_at: at(1)
    })

    window(root, 2, reader)
    assert [item] = Enum.filter(drift(root), &(&1.key == "drift:green"))
    assert item.addressee == "person"
    assert item.reason =~ "green"
    assert item.reason =~ "190"
    assert holds(root) == []
  end

  test "an unreadable goal is unmeasured, never off target", %{dir: dir} do
    root = fixture(dir, [goal("green", "time_to_green_minutes", "vitals:missing")])
    reader = fn _source, _goal -> {:error, "no reader of vitals:missing"} end

    window(root, 0, reader)
    window(root, 1, reader)

    [_, entry] = root |> Orchestrator.list(kind: "vitals") |> Enum.sort_by(& &1.key)
    assert entry.data["drift"]["unmeasured"] == ["green"]
    assert entry.data["drift"]["off_target"] == []
    assert Enum.filter(drift(root), &(&1.key == "drift:green")) == []
  end
end
