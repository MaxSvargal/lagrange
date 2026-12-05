# protects: coding-loop/FR-877 the watch raises a plan item missed at its due time
defmodule Lagrange.Loop.PlanDueTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Inbox, PlanItems}
  alias Lagrange.Loop.Store.Event

  @now ~U[2026-11-25 01:01:00Z]

  defp fixture(dir) do
    root =
      repo!(dir, %{"alpha-change" => %{meta: "status: approved\n", tasks: tasks(["1.1 One"])}})

    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["checkout", "-q", "-b", "lane/c"])
    {root, lane}
  end

  defp add!(root, id, opts) do
    {:ok, _} = PlanItems.add(root, id, [base: "main"] ++ opts)
  end

  defp recorded(root, kind) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == ^kind)
    |> Ash.read!()
  end

  defp plan_items(root),
    do: Enum.filter(Inbox.items(root), &String.starts_with?(&1.key || "", "plan:"))

  @tag scenario: "coding-loop/FR-877/S1"
  test "a due lane with no start is raised once", %{dir: dir} do
    {root, _lane} = fixture(dir)
    add!(root, "p1", due: "2026-11-25T01:00:00Z", lane: "lane-a")

    tick(root, now: @now)
    tick(root, now: DateTime.add(@now, 60, :second))

    assert [item] = plan_items(root)
    assert item.key == "plan:p1"
    assert item.addressee == "orchestrator"
    assert item.reason =~ "lane-a"
    assert [%{data: %{"item" => "p1"}}] = recorded(root, "plan_missed")
  end

  @tag scenario: "coding-loop/FR-877/S2"
  test "a claimed change closes its item", %{dir: dir} do
    {root, lane} = fixture(dir)
    add!(root, "p2", due: "2026-11-25T01:00:00Z", starts: "alpha-change")

    tick(root, now: @now)
    assert [%{key: "plan:p2"}] = plan_items(root)

    LagrangeTestKit.Shell.capture()
    Mix.Tasks.Lagrange.Loop.command(["claim", "alpha-change"], root: lane)

    tick(root, now: DateTime.add(@now, 60, :second))
    tick(root, now: DateTime.add(@now, 120, :second))

    assert plan_items(root) == []
    assert [%{data: %{"item" => "p2"}}] = recorded(root, "plan_started")
  end

  @tag scenario: "coding-loop/FR-877/S3"
  test "an item not yet due is not raised", %{dir: dir} do
    {root, _lane} = fixture(dir)
    add!(root, "p3", due: "2026-11-25T01:11:00Z", bridge: "rotate the key")

    tick(root, now: @now)

    assert plan_items(root) == []
    assert recorded(root, "plan_missed") == []
  end

  test "an item is raised at its due minute", %{dir: dir} do
    {root, _lane} = fixture(dir)
    add!(root, "p4", due: "2026-11-25T01:00:00Z", bridge: "rotate the key")

    tick(root, now: ~U[2026-11-25 01:00:00Z])

    assert [%{key: "plan:p4"}] = plan_items(root)
  end
end
