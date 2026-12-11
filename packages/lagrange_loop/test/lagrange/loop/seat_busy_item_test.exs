# protects: coding-loop/FR-2132 a seat whose coding share over the last 60 minutes is under 90% while no idle minute counts under no_work opens one seat-busy item naming the share, the idle slot-minutes by cause and the top cause, and closes it at 90%
defmodule Lagrange.Loop.SeatBusyItemTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Seat
  alias Lagrange.Loop.Store.Item

  # The fake clock: the seat's first recorded tick.
  @start ~U[2026-12-03 10:00:00Z]

  defp at(minute), do: DateTime.add(@start, minute * 60)

  # One recorded watch tick of a seat of target 4 at `minute`: `idle` empty
  # slots under `cause`, the rest running.
  defp tick!(root, minute, idle, cause \\ "gate_wait") do
    Seat.record(root, %{
      "seat" => "mac",
      "at" => DateTime.to_iso8601(at(minute)),
      "target" => 4,
      "lanes" => 4,
      "running" => 4 - idle,
      "idle" => if(idle > 0, do: %{cause => idle}, else: %{})
    })
  end

  # Ticks `first..last`, the first `idle_ticks` of them with one slot idle
  # under `gate_wait`: `idle_ticks` idle slot-minutes of 240.
  defp hour!(root, first, idle_ticks, no_work_at \\ nil) do
    for m <- first..(first + 59) do
      cause = if m == no_work_at, do: "no_work", else: "gate_wait"
      tick!(root, m, if(m < first + idle_ticks, do: 1, else: 0), cause)
    end
  end

  defp items(root) do
    Item
    |> Ash.Query.for_read(:keyed, %{repo_root: root, key: "seat-busy:mac"})
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-2132/S1"
  test "gate waits under a busy target open one item", %{dir: root} do
    hour!(root, 0, 30)

    assert Seat.busy_item(root, at(60), []) == :open
    tick!(root, 60, 1)
    assert Seat.busy_item(root, at(61), []) == :open

    assert [item] = items(root)
    assert is_nil(item.closed_at)
    assert item.reason =~ "87%"
    assert item.reason =~ "gate_wait 30"
    assert item.reason =~ "mostly gate_wait"

    assert %{"share" => 87, "idle_minutes" => %{"gate_wait" => 30}, "cause" => "gate_wait"} =
             item.data
  end

  @tag scenario: "coding-loop/FR-2132/S2"
  test "no work holds the item back", %{dir: root} do
    hour!(root, 0, 30, 29)

    assert Seat.busy_item(root, at(60), []) == :none
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-2132/S3"
  test "the item closes at 90%", %{dir: root} do
    hour!(root, 0, 30)
    assert Seat.busy_item(root, at(60), []) == :open

    hour!(root, 60, 20)
    assert Seat.busy_item(root, at(120), []) == :closed

    assert [item] = items(root)
    refute is_nil(item.closed_at)
  end

  test "with no tick records no item opens", %{dir: root} do
    assert Seat.busy_item(root, at(60), []) == :none
    assert items(root) == []
  end
end
