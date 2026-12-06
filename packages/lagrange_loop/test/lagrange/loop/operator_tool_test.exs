# protects: coding-loop/FR-2051 a tool's direction runs only under the operator's grants; the rest goes to the person
defmodule Lagrange.Loop.OperatorToolTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Digest, HealthPass, Inbox, Orchestrator, Strategy}
  alias Lagrange.Loop.Store.{Event, Hold}

  require Ash.Query

  @now ~U[2026-12-05 10:05:00Z]

  defp recorded(root),
    do: Event |> Ash.Query.filter(repo_root == ^root) |> Ash.read!()

  @tag scenario: "coding-loop/FR-2051/S2"
  test "coding-loop/FR-2051/S2 a tool asks for what no grant covers", %{dir: dir} do
    root = repo!(dir, %{})
    policy = Path.join(dir, "steward.exs")

    File.write!(policy, """
    [
      allow: [
        [
          id: "deploy-anywhere",
          action: :deploy,
          repo: "#{HealthPass.repository(root)}",
          trigger: [row: "direction", target: "production"]
        ]
      ]
    ]
    """)

    LagrangeTestKit.Shell.capture()

    Mix.Tasks.Lagrange.Loop.command(
      ~w(direction send --decision) ++
        [
          "deploy the base to production",
          "--reason",
          "the base is green",
          "--done",
          "production serves the base",
          "--evidence",
          "the deploy record",
          "--metric",
          "deploys_per_day",
          "--act",
          "deploy:production",
          "--tool",
          "strategist",
          "--operator",
          "ann",
          "--policy",
          policy
        ],
      root: root
    )

    assert_received {:mix_shell, :info, [line]}
    assert line =~ "direction:1 refused: no grant"

    assert [%{kind: "direction_closed", data: data}] = recorded(root)
    assert data["outcome"] == "refused"
    assert data["reason"] == "no grant"

    assert [item] = Inbox.items(root)
    assert item.key == "direction_ungranted:1"
    assert item.addressee == "person"
    assert item.reason =~ "strategist recommends for ann"
    assert item.reason =~ "deploy the base to production"
    assert item.data["tool"] == "strategist"
  end

  @tag scenario: "coding-loop/FR-2051/S1"
  test "coding-loop/FR-2051/S1 no tool configured", %{dir: dir} do
    root =
      repo!(dir, %{
        "a-change" => planned("status: approved\nmetric: time_to_green_minutes lower\n"),
        "b-change" => planned()
      })

    Ash.create!(Hold, %{repo_root: root, target: "all", reason: "quiet", by: "person"},
      action: :place
    )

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
        "priority" => [],
        "bets" => [],
        "read" => []
      })

    tick(root,
      now: @now,
      start: fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end,
      vitals: [
        load: fn -> 4.0 end,
        cpus: 10,
        seats: fn _root -> %{"heavy_seats" => 3, "held" => []} end,
        history: fn -> [] end,
        runs: fn _root -> [] end,
        claims: fn _root -> %{} end,
        goal_read: fn _source, _goal -> {:ok, 100} end
      ]
    )

    assert [entry] = Orchestrator.list(root, kind: "vitals")
    assert entry.data["drift"]["changes"] == 2
    assert entry.data["drift"]["share"] == "1/2"

    digest =
      Digest.read(root,
        now: @now,
        claims: fn _ -> %{} end,
        checkin: [state_dir: Path.join(dir, "state"), load: fn -> 4.0 end, cpus: 10]
      )

    assert digest["vitals"]["entry"]
    assert digest["drift"]["figures"]["share"] == "1/2"

    for item <- Inbox.items(root) do
      refute item.reason =~ "tool"
      refute item.data["tool"]
    end
  end
end
