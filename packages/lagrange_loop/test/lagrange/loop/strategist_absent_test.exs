# protects: coding-loop/FR-2057 a stopped strategist changes nothing: drift reaches the orchestrator and then the person
defmodule Lagrange.Loop.StrategistAbsentTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Orchestrator, Strategy}
  alias Lagrange.Loop.Store.{Hold, LedgerEntry, Setting}

  @now ~U[2026-12-05 10:05:00Z]

  defp at(n), do: DateTime.add(@now, n * 3600)

  defp window(root, n) do
    start = fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end

    tick(root,
      now: at(n),
      start: start,
      vitals: [
        load: fn -> 4.0 end,
        cpus: 10,
        seats: fn _root -> %{"heavy_seats" => 3, "held" => []} end,
        history: fn -> [] end,
        runs: fn _root -> [] end,
        claims: fn _root -> %{} end,
        goal_read: fn _source, _goal -> {:ok, 190} end
      ]
    )
  end

  defp green(root), do: Enum.filter(Inbox.items(root), &(&1.key == "drift:green"))

  @tag scenario: "coding-loop/FR-2057/S3"
  test "coding-loop/FR-2057/S3 no strategist running", %{dir: dir} do
    root =
      repo!(dir, %{
        "a-change" => planned("status: approved\nmetric: time_to_green_minutes lower\n")
      })

    Ash.create!(Hold, %{repo_root: root, target: "all", reason: "quiet", by: "person"},
      action: :place
    )

    Ash.create!(Setting, %{key: "turns", value: "1"}, action: :put)

    {:ok, _} =
      Strategy.set(root, "ann", %{
        "goals" => [
          %{
            "id" => "green",
            "metric" => "time_to_green_minutes",
            "target" => "<= 120",
            "date" => "2026-12-15",
            "source" => "vitals:time_to_green_minutes"
          }
        ],
        "priority" => ["lagrange/green"],
        "bets" => [],
        "read" => ["time_to_green_minutes 190 on 2026-12-05"]
      })

    window(root, 0)
    window(root, 1)
    assert [item] = green(root)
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

    window(root, 2)
    assert [item] = green(root)
    assert item.addressee == "person"

    assert Orchestrator.list(root, kind: "strategy_pass") == []

    for item <- Inbox.rows(root) do
      assert item.addressee in ["orchestrator", "person"]
      refute "#{item.reason} #{inspect(item.data)}" =~ "strategist"
    end
  end
end
