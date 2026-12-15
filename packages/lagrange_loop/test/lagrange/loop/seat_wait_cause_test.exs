# protects: coding-loop/FR-10155 a lock wait counts as claim and a wait on a change as dependency, whatever the holder's path or the change's name; coding-loop/FR-10156 the seat-idle item names the holder whose locks most waiting changes wait on
defmodule Lagrange.Loop.SeatWaitCauseTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Seat
  alias Lagrange.Loop.Store.Item

  @now ~U[2026-12-15 09:00:00Z]

  @held "held by loop:/home/gate/loops/resher for change 24-x"

  @tag scenario: "coding-loop/FR-10155/S1"
  test "a lock held by a gate loop is a claim, a change named checks is a dependency" do
    assert Seat.cause("waiting on the migration lock #{@held}") == "claim"
    assert Seat.cause("waiting on the path lock of openspec/changes/24-x/scr #{@held}") == "claim"
    assert Seat.cause("waiting on 26-add-landed-costs-checks, a draft") == "dependency"
    assert Seat.cause("waiting on 31-landed-goods") == "dependency"
  end

  defp waiting do
    [
      {"25-a", "waiting on the migration lock #{@held}"},
      {"26-b", "waiting on the path lock of docs/roadmap.md #{@held}"},
      {"27-c", "waiting on the shape lock of App.Stock.Item held by d's loop"},
      {"28-e", "waiting on 24-x"}
    ]
  end

  @tag scenario: "coding-loop/FR-10156/S1"
  test "the holder is the change whose locks the most waiting changes wait on" do
    assert %{
             "holder" => "24-x",
             "changes" => 2,
             "locks" => ["the migration lock", "the path lock of docs/roadmap.md"]
           } = Seat.holder(waiting())

    assert Seat.holder([{"28-e", "waiting on 24-x"}]) == nil
  end

  @tag scenario: "coding-loop/FR-10156/S2"
  test "the seat-idle item names the holder and its locks", %{dir: root} do
    for m <- 35..0//-1 do
      Seat.record(root, %{
        "seat" => "mac",
        "at" => DateTime.to_iso8601(DateTime.add(@now, -m * 60)),
        "target" => 7,
        "lanes" => 7,
        "running" => 4,
        "idle" => %{"claim" => 3}
      })
    end

    rows =
      for id <- ~w(25-a 26-b 27-c), do: %{id: id, status: "approved", open: [], priority: nil}

    assert Seat.item(root, @now, [], rows, waiting()) == :open

    assert [item] =
             Item
             |> Ash.Query.for_read(:keyed, %{repo_root: root, key: "seat-idle:mac"})
             |> Ash.read!()

    assert item.reason =~ "2 changes wait on locks held by 24-x: the migration lock"
    assert %{"holder" => %{"holder" => "24-x", "changes" => 2}} = item.data
  end
end
