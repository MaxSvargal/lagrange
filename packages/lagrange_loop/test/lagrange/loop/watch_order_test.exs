# protects: coding-loop/FR-1918 the host profile's order of repositories: a repository's watch starts no code loop and no plan while a repository listed before it waits for a slot, starts as before once none waits, and a repository listed first does not leave its slots to one listed after it
defmodule Lagrange.Loop.WatchOrderTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, Inbox, Limits, Watch}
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

  defp ctx(root, limit, order) do
    live = Watch.live(root)
    others = Limits.holders(root)

    %{
      paused: nil,
      limit: limit,
      live: live,
      in_flight: length(live) + Enum.sum(for {_, h} <- others, do: h.running),
      others: others,
      order: Limits.order(root, others, order),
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

  defp tick(root, rows, limit, order \\ []) do
    decision = Watch.decide(rows, ctx(root, limit, order))
    Inbox.waits(root, decision.waiting)
    for [change] <- decision.start, do: running!(root, change)
    decision
  end

  defp repos(dir), do: {Path.join(dir, "resher"), Path.join(dir, "lagrange")}

  @order ["resher", "lagrange"]

  @tag scenario: "coding-loop/FR-1918/S1"
  test "coding-loop/FR-1918/S1 a repository waits while one listed before it waits for a slot",
       %{dir: dir} do
    {product, platform} = repos(dir)
    [first | _] = for i <- 1..8, do: running!(product, "p#{i}")

    assert tick(product, [row("p9")], 8, @order).start == []
    Ash.update!(first, %{outcome: :converged}, action: :finish)

    decision = tick(platform, [row("l1"), %{row("l2") | planned: false}], 8, @order)

    assert decision.start == []
    assert decision.plan == []
    assert {"l1", "waiting behind resher, first in the host's order"} in decision.waiting

    assert tick(product, [row("p9")], 8, @order).start == [["p9"]]
  end

  @tag scenario: "coding-loop/FR-1918/S2"
  test "coding-loop/FR-1918/S2 with nothing waiting before it a repository starts as before",
       %{dir: dir} do
    {product, platform} = repos(dir)
    running!(product, "p1")

    decision = tick(platform, [row("l1"), row("l2"), %{row("l3") | planned: false}], 8, @order)

    assert decision.start == [["l1"], ["l2"]]
    assert decision.plan == ["l3"]
  end

  @tag scenario: "coding-loop/FR-1918/S3"
  test "coding-loop/FR-1918/S3 the first repository keeps its slots from one listed after it",
       %{dir: dir} do
    {product, platform} = repos(dir)
    for i <- 1..4, do: running!(product, "p#{i}")
    for i <- 1..2, do: running!(platform, "l#{i}")

    assert tick(platform, [row("l3")], 6).start == []
    assert tick(product, [row("p5")], 8).start == []

    assert tick(product, [row("p5")], 8, @order).start == [["p5"]]
  end

  @tag scenario: "coding-loop/FR-1918/S4"
  test "coding-loop/FR-1918/S4 a repository the order does not name comes after every named one",
       %{dir: dir} do
    {product, _platform} = repos(dir)
    other = Path.join(dir, "unnamed")

    assert Limits.order(other, %{product => %{running: 1, waiting: true}}, @order) ==
             %{ahead: [product], behind: []}

    assert Limits.order(product, %{other => %{running: 1, waiting: true}}, @order) ==
             %{ahead: [], behind: [other]}
  end

  @tag scenario: "coding-loop/FR-1918/S5"
  test "coding-loop/FR-1918/S5 the host profile holds the order as a list of names",
       %{dir: dir} do
    path = Path.join(dir, "loop_host.exs")

    File.write!(path, inspect(root: Path.join(dir, "r"), order: @order))

    assert {:ok, %HostProfile{order: @order}} =
             HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})

    File.write!(path, inspect(root: Path.join(dir, "r")))
    assert {:ok, %HostProfile{order: []}} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})

    for bad <- ["resher", [:resher], ["resher", "resher"], [""]] do
      File.write!(path, inspect(root: Path.join(dir, "r"), order: bad))
      assert {:error, text} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
      assert text =~ "order", inspect(bad)
    end
  end
end
