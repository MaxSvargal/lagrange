defmodule Lagrange.Loop.PlanMetricsTest do
  # protects: coding-loop/FR-880 metrics --weeks shows per ISO week, by due
  # time, the plan items due, the ones started on time, their share and the
  # count escalated, marking a week that misses.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Steward.Wakes
  alias Lagrange.Loop.Store.Event

  defp record!(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

  defp item!(root, id, due, started) do
    record!(root, "plan_started", %{"item" => id, "due" => due, "at" => started})
  end

  @tag scenario: "coding-loop/FR-880/S1"
  test "a week with a missed item misses the target", %{dir: dir} do
    root = repo!(dir, %{})
    item!(root, "a", "2026-11-17T09:00:00Z", "2026-11-17T08:00:00Z")
    item!(root, "b", "2026-11-18T09:00:00Z", "2026-11-18T09:00:00Z")
    item!(root, "c", "2026-11-19T09:00:00Z", "2026-11-19T07:00:00Z")
    record!(root, "plan_missed", %{"item" => "d", "due" => "2026-11-20T09:00:00Z"})
    record!(root, "plan_escalated", %{"item" => "d", "at" => "2026-11-20T10:00:00Z"})
    item!(root, "d", "2026-11-20T09:00:00Z", "2026-11-20T18:00:00Z")

    assert [week] = Wakes.weeks(root, 1, ~U[2026-11-22 12:00:00Z])

    assert Map.take(week, ~w(week plan_due plan_on_time plan_share plan_escalated plan_miss)) ==
             %{
               "week" => "2026-W47",
               "plan_due" => 4,
               "plan_on_time" => 3,
               "plan_share" => 75,
               "plan_escalated" => 1,
               "plan_miss" => true
             }
  end

  test "a week with every item on time and none escalated has no mark", %{dir: dir} do
    root = repo!(dir, %{})
    item!(root, "a", "2026-11-17T09:00:00Z", "2026-11-17T08:00:00Z")

    assert [week] = Wakes.weeks(root, 1, ~U[2026-11-22 12:00:00Z])
    assert {week["plan_due"], week["plan_share"], week["plan_miss"]} == {1, 100, false}
  end

  test "a week without plan items has no share", %{dir: dir} do
    root = repo!(dir, %{})
    assert [week] = Wakes.weeks(root, 1, ~U[2026-11-22 12:00:00Z])
    assert {week["plan_due"], week["plan_share"], week["plan_miss"]} == {0, nil, false}
  end
end
