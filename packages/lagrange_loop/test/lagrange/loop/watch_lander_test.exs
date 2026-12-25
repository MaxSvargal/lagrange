# protects: coding-loop/FR-598 the watch starts the lander when the queue holds an entry no one lands
defmodule Lagrange.Loop.WatchLanderTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Gatehouse.OpenSpec.Land.{Lock, Store}
  alias Lagrange.Loop.Store.{Event, Hold}

  # A product whose land queue holds branch `a`'s entry, with no owner.
  defp queued!(dir, config) do
    root = repo!(dir, %{}, config: config)
    lane = Path.join(dir, "lane-a")
    git!(root, ["worktree", "add", "-q", "-b", "a", lane, "main"])
    {:ok, _} = Queue.enqueue(root, "a", change: "a", lane: lane)
    root
  end

  defp started(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == "lander_started"))
  end

  @tag scenario: "coding-loop/FR-598/S1"
  test "coding-loop/FR-598/S1 a queued entry starts one lander", %{dir: dir} do
    root = queued!(dir, "[]")

    tick(root)

    assert_received {:started, "land", [], _}
    assert [event] = started(root)
    assert event.data["queued"] == 1

    {:ok, lander} = Lock.take(Store.dir(root))

    try do
      tick(root)
    after
      Lock.release(Store.dir(root), lander)
    end

    refute_received {:started, "land", _, _}
    assert length(started(root)) == 1
  end

  @tag scenario: "coding-loop/FR-12296/S5"
  test "a pause of the whole loop holds no lander", %{dir: dir} do
    root = queued!(dir, "[]")

    Ash.create!(Hold, %{repo_root: root, target: "all", reason: "deploy window", by: "ann"},
      action: :place
    )

    assert Lagrange.Loop.Watch.paused(root) == "paused by ann: deploy window"
    tick(root)
    assert_received {:started, "land", [], _}
  end

  @tag scenario: "coding-loop/FR-598/S2"
  test "coding-loop/FR-598/S2 no lander when the switch is off", %{dir: dir} do
    root = queued!(dir, "[land: [auto: false]]")

    assert %{commit: _} = tick(root)

    refute_received {:started, "land", _, _}
    assert started(root) == []
  end

  test "an entry whose owner lives, or that was returned at its head, starts no lander", %{
    dir: dir
  } do
    root = queued!(dir, "[]")
    lane = Path.join(dir, "lane-b")
    git!(root, ["worktree", "add", "-q", "-b", "b", lane, "main"])
    Queue.dequeue(root, "a")
    {:ok, _} = Queue.enqueue(root, "b", lane: lane, owner: true)

    tick(root)
    refute_received {:started, "land", _, _}

    Queue.dequeue(root, "b")
    {:ok, entry} = Queue.enqueue(root, "a", change: "a", lane: Path.join(dir, "lane-a"))
    Store.log(Store.dir(root), %{"branch" => "a", "head" => entry["head"], "outcome" => "failed"})

    tick(root)
    refute_received {:started, "land", _, _}
    assert started(root) == []
  end
end
