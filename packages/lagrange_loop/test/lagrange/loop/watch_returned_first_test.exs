# protects: coding-loop/FR-10157 a change whose newest landing event is land_returned starts before new approved work, so a returned run is repaired instead of starving behind new starts
defmodule Lagrange.Loop.WatchReturnedFirstTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Train, Watch}
  alias Lagrange.Loop.Store.{Event, Loop}

  defp row(id) do
    %{
      id: id,
      status: "approved",
      planned: true,
      plan_ready: false,
      open: [],
      dangling: [],
      priority: nil,
      locks: [],
      apps: [],
      tasks: 1,
      specs: true
    }
  end

  defp ctx(root, returned) do
    %{
      target: 1,
      lanes: 7,
      paused: nil,
      limit: nil,
      live: Watch.live(root),
      plan_approval: :auto,
      line_tasks: 0,
      followups: MapSet.new(),
      followups_max: 10,
      ran: MapSet.new(),
      planning: MapSet.new(),
      returned: returned
    }
  end

  defp event!(root, change, kind) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: [change]}, action: :start)
      |> Ash.update!(%{outcome: :converged}, action: :finish)

    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, change: change, kind: kind, data: %{}},
      action: :record
    )
  end

  @tag scenario: "coding-loop/FR-10157/S1"
  test "a returned change takes the one free slot before new work", %{dir: root} do
    rows = Enum.map(~w(a b zz), &row/1)

    assert Watch.decide(rows, ctx(root, MapSet.new())).start == [["a"]]
    assert Watch.decide(rows, ctx(root, MapSet.new(["zz"]))).start == [["zz"]]
  end

  @tag scenario: "coding-loop/FR-10157/S2"
  test "returned holds the changes whose newest landing event is land_returned", %{dir: root} do
    event!(root, "zz", "land_queued")
    event!(root, "zz", "land_returned")
    event!(root, "y", "land_returned")
    event!(root, "y", "land_queued")
    event!(root, "x", "landed")

    assert Train.returned(root) == MapSet.new(["zz"])
  end
end
