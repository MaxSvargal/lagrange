# protects: coding-loop/FR-269 the watch starts a finished change again once per base commit, and a critical one waits on a person
defmodule Lagrange.Loop.WatchFinishedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Watch}

  defp row(id, extra \\ %{}) do
    Map.merge(
      %{
        id: id,
        status: "approved",
        planned: true,
        plan_ready: false,
        open: [],
        dangling: [],
        priority: nil,
        stream: nil,
        locks: [],
        apps: [],
        tasks: 0,
        specs: true,
        state: :approved,
        person: [],
        radius: "coupled",
        origin: nil,
        finished: true
      },
      extra
    )
  end

  defp ctx(extra) do
    Map.merge(
      %{
        paused: nil,
        limit: nil,
        live: [],
        plan_approval: :auto,
        line_tasks: 0,
        followups: MapSet.new(),
        followups_max: 10,
        ran: MapSet.new(["c"]),
        planning: MapSet.new(),
        tried: MapSet.new(),
        person_items: %{}
      },
      extra
    )
  end

  @tag scenario: "coding-loop/FR-269/S4"
  test "coding-loop/FR-269/S4 the watch starts a finished change again on a new base commit" do
    assert %{start: [["c"]], waiting: []} = Watch.decide([row("c")], ctx(%{}))

    assert %{start: [], waiting: [{"c", tried}]} =
             Watch.decide([row("c")], ctx(%{tried: MapSet.new(["c"])}))

    assert tried =~ "already started at this base commit"

    assert %{start: [], waiting: [{"c", item}]} =
             Watch.decide([row("c")], ctx(%{person_items: %{"c" => "SCR 1.md is undecided"}}))

    assert item == "waiting on the person's item: SCR 1.md is undecided"

    assert %{start: [], waiting: []} = Watch.decide([row("c", %{finished: false})], ctx(%{}))
  end

  @tag scenario: "coding-loop/FR-269/S5"
  test "coding-loop/FR-269/S5 a finished critical change waits on a person", %{dir: dir} do
    assert %{start: [], waiting: [{"c", reason}]} =
             Watch.decide([row("c", %{radius: "critical"})], ctx(%{ran: MapSet.new()}))

    assert reason =~ "mix lagrange.loop run c"

    ticked = String.replace(tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]), "- [ ]", "- [x]")

    root =
      repo!(dir, %{"c" => planned("status: approved\n", %{tasks: ticked, radius: "critical"})})

    decision = tick(root)

    assert decision.start == []
    refute_received {:started, _, _, _}
    assert {"c", reason} in decision.waiting

    assert [item] =
             Enum.filter(Inbox.items(root), &(&1.addressee == "person" and is_nil(&1.closed_at)))

    assert item.change == "c"
    assert item.key == "archive:critical:c"
    assert item.reason =~ "mix lagrange.loop run c"
  end
end
