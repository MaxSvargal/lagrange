# protects: coding-loop/FR-717 a same-ask hold lifts at the next tick once fewer than 3 of its runs still wait undecided; a watch tick over store rows, which no declaration derives
defmodule Lagrange.Loop.SameAskLiftTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Hold, Item, TaskRun}

  require Ash.Query

  defp parked!(root, change, ask) do
    loop = parked_loop!(root, change)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "b"},
      action: :start
    )
    |> Ash.update!(%{ask: ask, ref: "refs/loop/x/1.1"}, action: :park)
  end

  defp holds(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == "change:c" and repo_root == ^root)
    |> Ash.read!()
  end

  defp held!(root) do
    runs = for id <- ~w(1a2b3c4d 5e6f7a8b 9c0d1e2f), do: parked!(root, "c", "gate red on #{id}")
    tick(root)
    assert [_] = holds(root)
    assert [_] = Enum.filter(Inbox.items(root), &(&1.kind == "same_ask"))
    runs
  end

  @tag scenario: "coding-loop/FR-717/S1"
  test "a hold whose runs ended lifts at the next tick", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    [failed, stalled, answered] = held!(root)

    failed |> Ash.update!(%{}, action: :resume) |> Ash.update!(%{}, action: :fault)
    stalled |> Ash.update!(%{}, action: :resume) |> Ash.update!(%{}, action: :stall)

    Item
    |> Ash.create!(
      %{
        repo_root: root,
        kind: "ask",
        addressee: "person",
        change: "c",
        reason: answered.ask,
        target: "ask:" <> answered.id
      },
      action: :hold
    )
    |> Ash.update!(%{decision: "go on", decided_by: "p"}, action: :decide)

    tick(root)

    assert holds(root) == []
    assert [%{lifted_by: "watch"}] = Ash.read!(Hold)
    assert Enum.filter(Inbox.items(root), &(&1.kind == "same_ask")) == []

    assert [lift] = Enum.filter(Ash.read!(Event), &(&1.kind == "hold_lifted"))
    assert lift.data["waiting"] == 0
    assert lift.data["lifted_by"] == "watch"
  end

  @tag scenario: "coding-loop/FR-717/S2"
  test "a hold with three waiting runs stays", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    held!(root)
    tick(root)
    assert [_] = holds(root)
  end
end
