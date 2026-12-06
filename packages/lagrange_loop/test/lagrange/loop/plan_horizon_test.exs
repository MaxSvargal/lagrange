# protects: coding-loop/FR-2040 the clock entry keeps a 12-hour plan and the brief says whether the person is there
defmodule Lagrange.Loop.PlanHorizonTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Attended, Inbox, Orchestrator, PlanItems}
  alias Lagrange.Loop.Store.Event

  @now ~U[2026-12-05 10:05:00Z]

  defp seams do
    [
      load: fn -> 1.0 end,
      cpus: 10,
      seats: fn _root -> %{"heavy_seats" => 3, "held" => []} end,
      history: fn -> [] end,
      runs: fn _root -> [] end
    ]
  end

  defp act!(root, actor, at) do
    Ash.Seed.seed!(Event, %{
      repo_root: root,
      kind: "act",
      data: %{"command" => "status", "subject" => "", "person" => "max", "actor" => actor},
      inserted_at: at
    })
  end

  defp add!(root, id, hours) do
    due = @now |> DateTime.add(hours * 3600) |> DateTime.to_iso8601()
    {:ok, _} = PlanItems.add(root, id, base: "main", due: due, bridge: "step #{id}")
  end

  defp horizon(root), do: Enum.filter(Inbox.items(root), &(&1.key == "plan_horizon"))

  @tag scenario: "coding-loop/FR-2040/S1"
  test "coding-loop/FR-2040/S1 a 4-hour plan with no person act opens the horizon item",
       %{dir: dir} do
    root = repo!(dir, %{})
    add!(root, "p1", 2)
    add!(root, "p2", 4)
    act!(root, "person", DateTime.add(@now, -90 * 60))
    act!(root, "orchestrator", DateTime.add(@now, -10 * 60))

    tick(root, now: @now, vitals: seams())

    assert [item] = horizon(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "4.0 h"
    assert Attended.state(root, now: @now) == :unattended

    brief = Orchestrator.brief(root, now: @now, base: "main")
    assert brief.attended == "attended: false"
    refute brief.body =~ "attended:"

    LagrangeTestKit.Shell.capture()

    Mix.Tasks.Lagrange.Loop.command(
      ["brief", "--orchestrator", "--json", "--read-only", "--base", "main"],
      root: root
    )

    assert_received {:mix_shell, :info, [json]}
    assert JSON.decode!(json)["attended"] == false

    act!(root, "person", DateTime.add(@now, 60))
    assert Attended.state(root, now: DateTime.add(@now, 120)) == :attended

    add!(root, "p3", 13)
    tick(root, now: DateTime.add(@now, 3600), vitals: seams())

    assert horizon(root) == []
  end
end
