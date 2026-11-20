# protects: coding-loop/FR-522 the repositories of one loop database share its limit: a repository under its share takes the next slot, one over it starts nothing while another waits under its share, and the wait line names the share and who holds the slots
defmodule Lagrange.Loop.WatchShareTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Limits, Watch}
  alias Lagrange.Loop.Store.Loop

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

  # The watch's view of `root` on the shared store: its own live loops, the
  # other repositories' loops and waits, and the database's loops in flight.
  defp ctx(root, limit) do
    live = Watch.live(root)
    others = Limits.holders(root)

    %{
      paused: nil,
      limit: limit,
      live: live,
      in_flight: length(live) + Enum.sum(for {_, h} <- others, do: h.running),
      others: others,
      plan_approval: :auto,
      line_tasks: 0,
      followups: MapSet.new(),
      followups_max: 10,
      ran: MapSet.new(),
      planning: MapSet.new()
    }
  end

  defp running!(root, change),
    do: Ash.create!(Loop, %{repo_root: root, changes: [change]}, action: :start)

  # One tick of the watch of `root` over `rows`: decide, then record the waits
  # the way `Watch.tick/2` does.
  defp tick(root, rows, limit) do
    decision = Watch.decide(rows, ctx(root, limit))
    Inbox.waits(root, decision.waiting)
    for [change] <- decision.start, do: running!(root, change)
    decision
  end

  defp repos(dir), do: {Path.join(dir, "alpha"), Path.join(dir, "beta")}

  defp a_full!(a), do: for(i <- 1..8, do: running!(a, "a#{i}"))

  @tag scenario: "coding-loop/FR-522/S1"
  test "coding-loop/FR-522/S1 a starved repository takes the next slot", %{dir: dir} do
    {a, b} = repos(dir)
    [first | _] = a_full!(a)
    a_rows = for i <- 9..12, do: row("a#{i}")
    b_rows = [row("b1")]

    assert tick(b, b_rows, 8).start == []

    Ash.update!(first, %{outcome: :converged}, action: :finish)

    assert tick(a, a_rows, 8).start == []
    assert tick(b, b_rows, 8).start == [["b1"]]
    assert length(Watch.live(a)) == 7
  end

  @tag scenario: "coding-loop/FR-522/S2"
  test "coding-loop/FR-522/S2 an idle repository leaves its share to the other", %{dir: dir} do
    {a, _b} = repos(dir)
    a_rows = for i <- 1..10, do: row("a#{i}")

    assert length(tick(a, a_rows, 8).start) == 8
  end

  @tag scenario: "coding-loop/FR-522/S3"
  test "coding-loop/FR-522/S3 the wait names the share", %{dir: dir} do
    {a, b} = repos(dir)
    a_full!(a)

    decision = tick(b, [row("b1")], 8)

    assert {"b1", "waiting: share 4 of 8, held by alpha: 8"} in decision.waiting
  end
end
