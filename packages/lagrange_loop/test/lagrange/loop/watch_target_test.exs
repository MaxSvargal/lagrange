# protects: coding-loop/FR-561 a seat's watch starts loops up to its target, the profile's lanes; over the load bound the target falls one per tick to lanes_min and rises one per tick after 10 calm minutes; no running loop stops and a change another seat claims never starts
defmodule Lagrange.Loop.WatchTargetTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, Seat, Watch}
  alias Lagrange.Loop.Store.Loop

  @t0 ~U[2026-12-03 10:00:00Z]
  @calm %{load: 1.0, cores: 4, steal: 0.0}
  @over %{load: 12.0, cores: 4, steal: 0.0}

  defp seat, do: %{name: "mac", lanes: 7, lanes_min: 5, per_core: 2.0}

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

  defp ctx(root, target, extra \\ %{}) do
    Map.merge(
      %{
        target: target,
        lanes: 7,
        paused: nil,
        limit: nil,
        live: Watch.live(root),
        plan_approval: :auto,
        line_tasks: 0,
        followups: MapSet.new(),
        followups_max: 10,
        ran: MapSet.new(),
        planning: MapSet.new()
      },
      extra
    )
  end

  defp running!(root, change),
    do: Ash.create!(Loop, %{repo_root: root, changes: [change]}, action: :start)

  # One watch tick of the seat in `root` at `at` with the host's `reading`:
  # the target, the start rule under it, the started loops and the record.
  defp tick(root, rows, at, reading) do
    target = Seat.target(root, seat(), at, fn -> reading end)
    live = for l <- Watch.live(root), c <- l.changes, do: c
    decision = Watch.decide(Enum.reject(rows, &(&1.id in live)), ctx(root, target["target"]))
    for [change] <- decision.start, do: running!(root, change)
    running = length(Watch.live(root))
    Seat.record(root, Map.merge(target, %{"at" => DateTime.to_iso8601(at), "running" => running}))
    Map.put(decision, :target, target["target"])
  end

  defp ids(prefix, n), do: for(i <- 1..n, do: "#{prefix}#{i}")

  @tag scenario: "coding-loop/FR-561/S1"
  test "a seat under target starts work up to it and records the target", %{dir: root} do
    for id <- ids("r", 4), do: running!(root, id)
    rows = Enum.map(ids("c", 5), &row/1)

    decision = tick(root, rows, @t0, @calm)

    assert decision.target == 7
    assert length(decision.start) == 3
    assert length(Watch.live(root)) == 7
    assert %{"target" => 7, "running" => 7} = Seat.last(root)

    for {_id, reason} <- decision.waiting,
        do: assert(reason == "waiting: the seat's target of 7 loops")
  end

  @tag scenario: "coding-loop/FR-561/S2"
  test "load narrows the target one per tick and calm widens it one per tick", %{dir: root} do
    loops = for id <- ids("r", 7), do: running!(root, id)
    rows = Enum.map(ids("c", 2), &row/1)

    over =
      for n <- 0..2 do
        decision = tick(root, rows, DateTime.add(@t0, n * 60), @over)
        assert decision.start == []
        decision.target
      end

    assert over == [6, 5, 5]
    assert length(Watch.live(root)) == 7

    for loop <- Enum.take(loops, 2),
        do: Ash.update!(loop, %{outcome: :converged}, action: :finish)

    still = tick(root, rows, DateTime.add(@t0, 180), @over)
    assert still.target == 5
    assert still.start == []

    assert Enum.all?(
             still.waiting,
             &(elem(&1, 1) == "waiting: the seat's target of 5 loops, narrowed from 7 under load")
           )

    calm_from = DateTime.add(@t0, 240)

    before =
      for minutes <- [0, 5, 9] do
        decision = tick(root, rows, DateTime.add(calm_from, minutes * 60), @calm)
        assert decision.start == []
        decision.target
      end

    assert before == [5, 5, 5]

    first = tick(root, rows, DateTime.add(calm_from, 600), @calm)
    assert first.target == 6
    assert length(first.start) == 1

    second = tick(root, rows, DateTime.add(calm_from, 630), @calm)
    assert second.target == 7
    assert length(second.start) == 1
    assert length(Watch.live(root)) == 7

    recorded =
      Lagrange.Loop.Store.Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Enum.filter(&(&1.kind == Seat.kind()))
      |> Enum.map(& &1.data["target"])

    assert recorded == [6, 5, 5, 5, 5, 5, 5, 6, 7]
  end

  @tag scenario: "coding-loop/FR-561/S3"
  test "a change another seat claims is not started", %{dir: root} do
    rows = [row("x"), row("y")]
    claimed = %{"x" => "the loop host's loop"}

    decision = Watch.decide(rows, ctx(root, 7, %{claimed: claimed}))

    assert decision.start == [["y"]]
    assert {"x", "waiting on the claim held by the loop host's loop"} in decision.waiting
  end

  @tag scenario: "coding-loop/FR-561/S1"
  test "a profile reads lanes_min, defaults it to lanes and refuses a non-positive one", %{
    dir: dir
  } do
    path = Path.join(dir, "loop_host.exs")

    File.write!(path, "[lanes: 7, lanes_min: 5]")
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    assert %{lanes: 7, lanes_min: 5} = Seat.settings(profile, [])

    File.write!(path, "[lanes: 7]")
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    assert %{lanes: 7, lanes_min: 7} = Seat.settings(profile, [])

    File.write!(path, "[lanes: 7, lanes_min: 0]")
    assert {:error, reason} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    assert reason =~ "`lanes_min`"
  end

  test "an unread load never narrows the target" do
    refute Seat.over?(2.0, %{load: nil, cores: 4})
    assert Seat.next(%{"target" => 7}, seat(), false, @t0)["target"] == 7
  end
end
