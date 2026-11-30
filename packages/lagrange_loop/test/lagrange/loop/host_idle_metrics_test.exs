defmodule Lagrange.Loop.HostIdleMetricsTest do
  # protects: coding-loop/FR-432 metrics counts the minutes a host sat idle
  # behind asks, and such a day is not unattended.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Repo, Status}

  defp idle!(root, from, to) do
    key = "host_idle:" <> root

    item =
      Inbox.open(root, %{
        kind: "host_idle",
        addressee: "orchestrator",
        reason: "host idle: 1 changes parked on asks",
        key: key
      })

    Repo.query!("update items set inserted_at = $1, closed_at = $2 where id = $3", [
      from,
      to,
      Ecto.UUID.dump!(item.id)
    ])
  end

  @tag scenario: "coding-loop/FR-432/S1"
  test "a day's figure", %{dir: dir} do
    root = Path.join(dir, "product")
    idle!(root, ~U[2026-11-14 10:00:00Z], ~U[2026-11-14 13:20:00Z])
    idle!(root, ~U[2026-11-14 22:00:00Z], nil)

    assert [day, total] = Status.health_metrics(root, 1, ~U[2026-11-14 23:00:00Z])
    assert day["idle_parked_minutes"] == 260
    assert day["unattended"] == false
    assert total["idle_parked_minutes"] == 260
    assert total["unattended"] == false
  end

  @tag scenario: "coding-loop/FR-432/S2"
  test "over midnight", %{dir: dir} do
    root = Path.join(dir, "product")
    idle!(root, ~U[2026-11-14 23:30:00Z], ~U[2026-11-15 00:45:00Z])

    assert [one, two, total] = Status.health_metrics(root, 2, ~U[2026-11-15 12:00:00Z])
    assert {one["day"], one["idle_parked_minutes"]} == {"2026-11-14", 30}
    assert {two["day"], two["idle_parked_minutes"]} == {"2026-11-15", 45}
    assert total["idle_parked_minutes"] == 75
  end

  test "a day with no idle host counts none", %{dir: dir} do
    root = Path.join(dir, "product")

    assert [%{"idle_parked_minutes" => 0, "unattended" => true}, _] =
             Status.health_metrics(root, 1, ~U[2026-11-14 12:00:00Z])
  end
end
