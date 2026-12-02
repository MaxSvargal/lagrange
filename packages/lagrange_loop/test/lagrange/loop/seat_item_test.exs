# protects: coding-loop/FR-564 a seat below its target for alert_after minutes opens one inbox item naming the top cause, the minutes and the decision that fills most slots, opens no second one while it is open, and closes it at target
defmodule Lagrange.Loop.SeatItemTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Seat
  alias Lagrange.Loop.Store.Item

  @now ~U[2026-12-03 11:00:00Z]

  defp tick!(root, at, running, idle) do
    Seat.record(root, %{
      "seat" => "mac",
      "at" => DateTime.to_iso8601(at),
      "target" => 7,
      "lanes" => 7,
      "running" => running,
      "idle" => idle
    })
  end

  # A seat 3 below its target of 7 for `minutes` up to `@now`, its empty
  # slots waiting on unmet dependencies.
  defp below!(root, minutes) do
    for m <- minutes..0//-1,
        do: tick!(root, DateTime.add(@now, -m * 60), 4, %{"dependency" => 3})
  end

  defp row(id, status, open \\ []), do: %{id: id, status: status, open: open, priority: nil}

  defp rows(x_status) do
    [row("x", x_status) | for(id <- ~w(a b c), do: row(id, "approved", ["x"]))] ++
      [row("y", "draft"), row("d", "approved", ["y"])]
  end

  defp waiting,
    do: for(id <- ~w(a b c d), do: {id, "waiting on #{if id == "d", do: "y", else: "x"}"})

  # The seat's items, open or closed.
  defp seat_items(root) do
    Item
    |> Ash.Query.for_read(:keyed, %{repo_root: root, key: "seat-idle:mac"})
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-564/S1"
  test "one item names the cause, the minutes and the decision that fills most", %{dir: root} do
    below!(root, 35)

    assert Seat.item(root, @now, [], rows("draft"), waiting()) == :open
    tick!(root, DateTime.add(@now, 60), 4, %{"dependency" => 3})
    assert Seat.item(root, DateTime.add(@now, 60), [], rows("draft"), waiting()) == :open

    assert [item] = seat_items(root)
    assert is_nil(item.closed_at)
    assert item.reason =~ "dependency"
    assert item.reason =~ "36 minutes"
    assert item.reason =~ "approve x"
    assert item.reason =~ "3 changes"
    assert %{"cause" => "dependency", "decision" => %{"change" => "x", "starts" => 3}} = item.data
  end

  @tag scenario: "coding-loop/FR-564/S2"
  test "the item closes once the seat is back at target", %{dir: root} do
    below!(root, 35)
    assert Seat.item(root, @now, [], rows("draft"), waiting()) == :open

    at = DateTime.add(@now, 120)
    tick!(root, at, 7, %{})
    assert Seat.item(root, at, [], rows("approved"), []) == :closed

    assert [item] = seat_items(root)
    refute is_nil(item.closed_at)
  end

  test "a seat below target for less than alert_after opens no item", %{dir: root} do
    below!(root, 20)

    assert Seat.item(root, @now, [], rows("draft"), waiting()) == :none
    assert seat_items(root) == []
  end

  test "an item keeps its key when the cause moves", %{dir: root} do
    below!(root, 35)
    assert Seat.item(root, @now, [], rows("draft"), waiting()) == :open

    for m <- 1..40, do: tick!(root, DateTime.add(@now, m * 60), 4, %{"ask" => 3})
    later = DateTime.add(@now, 40 * 60)
    assert Seat.item(root, later, [], rows("draft"), waiting()) == :open

    assert [item] = seat_items(root)
    assert item.reason =~ "ask"
  end
end
