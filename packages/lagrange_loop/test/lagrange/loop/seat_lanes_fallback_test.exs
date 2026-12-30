# protects: coding-loop/FR-2257 a host with no lanes in its profile or loop: settings counts its seat at the watch's run limit, records each tick naming where its lanes came from, and a profile value keeps its place
defmodule Lagrange.Loop.SeatLanesFallbackTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, Seat, Watch}
  alias Lagrange.Loop.Store.Loop

  @now ~U[2026-12-11 10:00:00Z]
  @calm %{load: 1.0, cores: 4, steal: 0.0}

  defp running!(root, change),
    do: Ash.create!(Loop, %{repo_root: root, changes: [change]}, action: :start)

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

  # One tick of the seat in `root` under a run limit of `limit`: the target,
  # the decision the watch takes under it, and the tick record.
  defp tick(root, seat, limit, rows) do
    target = Seat.target(root, seat, @now, fn -> @calm end)
    live = Watch.live(root)

    decision =
      Watch.decide(rows, %{
        target: Seat.cap(seat, target),
        lanes: seat.lanes,
        paused: nil,
        limit: limit,
        live: live,
        plan_approval: :auto,
        line_tasks: 0,
        followups: MapSet.new(),
        followups_max: 10,
        ran: MapSet.new(),
        planning: MapSet.new()
      })

    counts = %{
      running: length(live),
      parked: 0,
      waiting: Enum.map(decision.waiting, &elem(&1, 1))
    }

    Seat.record(root, Seat.tick(seat, target, @now, counts))
    decision
  end

  @tag scenario: "coding-loop/FR-2257/S1"
  test "no lanes anywhere records the tick at the limit", %{dir: root} do
    seat = Seat.settings(nil, [], 6)
    assert %{lanes: 6, lanes_min: 6, lanes_from: "limit"} = seat

    for i <- 1..4, do: running!(root, "r#{i}")
    tick(root, seat, 6, [])

    assert %{
             "lanes" => 6,
             "target" => 6,
             "running" => 4,
             "idle" => %{"no_work" => 2},
             "lanes_from" => "limit"
           } = Seat.last(root)
  end

  @tag scenario: "coding-loop/FR-2257/S2"
  test "a profile value keeps its place", %{dir: root} do
    profile = %HostProfile{name: "srv", lanes: 3}
    seat = Seat.settings(profile, [lanes: 5], 6)
    assert %{lanes: 3, lanes_min: 3, lanes_from: "profile"} = seat
    assert %{lanes: 5, lanes_from: "loop"} = Seat.settings(nil, [lanes: 5], 6)

    for i <- 1..3, do: running!(root, "r#{i}")
    decision = tick(root, seat, 6, [row("c1"), row("c2")])

    assert decision.start == []
    assert %{"lanes" => 3, "target" => 3, "lanes_from" => "profile"} = Seat.last(root)
  end

  @tag scenario: "coding-loop/FR-12463/S1"
  test "a seat counts no more places than its warm slots", %{dir: root} do
    profile = %HostProfile{name: "srv", lanes: 40, slots: 2}
    seat = Seat.settings(profile, [], 6)
    assert %{lanes: 2, lanes_min: 2} = seat
    tick(root, seat, 6, [])
    assert %{"lanes" => 2, "idle" => %{"no_work" => 2}} = Seat.last(root)

    assert %{lanes: 2} = Seat.settings(%{profile | lanes: nil}, [lanes: 5], 6)
    assert %{lanes: 2} = Seat.settings(%{profile | lanes: nil}, [], 6)
    assert %{lanes: 40} = Seat.settings(%{profile | slots: 0}, [], 6)
    assert %{lanes: nil} = Seat.settings(%{profile | lanes: nil}, [], nil)
  end

  test "with no lanes and no limit the seat stays uncounted" do
    assert %{lanes: nil, lanes_min: nil, lanes_from: nil} = Seat.settings(nil, [], nil)
  end
end
