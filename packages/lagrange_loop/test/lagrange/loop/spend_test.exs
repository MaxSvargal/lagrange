# protects: coding-loop/FR-282 every end of a task counts, and a change that spends without closing a task is held
defmodule Lagrange.Loop.SpendTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Hold, Item}

  defp event!(root, change, kind, data) do
    Ash.create!(Event, %{repo_root: root, change: change, kind: kind, data: data},
      action: :record
    )
  end

  @tag scenario: ["coding-loop/FR-282/S1", "coding-loop/FR-1958/S3"]
  @tag subject: ["coding-loop/FR-282/S1", "coding-loop/FR-1958/S3/ten-parks-of-one-task"]
  test "ten parks of one task in ten runs open the stream's fix item, not a hold", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    for _ <- 1..10,
        do: event!(root, "c", "verdict", %{"task" => "plan", "verdict" => "waiting"})

    decision = tick(root)

    assert decision.start == [["c"]]

    assert [] =
             Hold
             |> Ash.Query.filter(repo_root == ^root and like(target, "stream:%"))
             |> Ash.read!()

    assert [item] =
             Item
             |> Ash.Query.filter(repo_root == ^root and kind == "fix" and is_nil(closed_at))
             |> Ash.read!()

    assert item.key == "stream:park:c"
    assert item.reason =~ "parks 1.0 of its last 10 tasks"
  end

  defp spent!(root, change) do
    event!(root, change, "closed", %{"task" => "0.1"})
    for _ <- 1..2, do: event!(root, change, "turn", %{"weighted" => 350_000})
  end

  defp spend_alerts(root), do: Enum.filter(Lagrange.Loop.Inbox.items(root), &(&1.kind == "spend"))

  @tag scenario: "coding-loop/FR-282/S2"
  test "a change over its spend is held once and starts no turn", %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned()}, config: "[session_tokens: 220_000, change_spend: 3]")

    spent!(root, "c")

    decision = tick(root)
    assert decision.start == []
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "held: change c spent 700000 tokens"
    assert reason =~ "resume --change c"

    assert tick(root).start == []
    assert [_] = spend_alerts(root)

    {{:ok, :waiting, _loop}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert ScriptedAgent.requests(script) == []

    assert {:ok, 1} = Lagrange.Loop.Spend.resume(root, "c", "person")
    # The next watch tick settles the loop the hold left waiting on no run (`coding-loop/FR-293`).
    Lagrange.Loop.Store.LoopMove.settle(root)
    assert {:ok, :converged, _} = elem(run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}]), 0)
  end

  @tag scenario: "coding-loop/FR-282/S3"
  test "cache re-reads do not hold a change", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    event!(root, "c", "closed", %{"task" => "0.1"})

    event!(root, "c", "turn", %{
      "input" => 0,
      "cache_creation" => 1_000_000,
      "cache_read" => 120_000_000,
      "output" => 200_000
    })

    decision = tick(root)
    refute List.keymember?(decision.waiting, "c", 0)
    assert decision.start == [["c"]]
    assert spend_alerts(root) == []
  end

  @tag scenario: "coding-loop/FR-282/S4"
  test "a change over its weighted spend is held", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    event!(root, "c", "closed", %{"task" => "0.1"})

    event!(root, "c", "turn", %{
      "input" => 0,
      "cache_creation" => 1_200_000,
      "cache_read" => 260_000_000,
      "output" => 300_000
    })

    decision = tick(root)
    assert decision.start == []
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "held: change c spent 16000000 tokens"
    assert reason =~ "= 13838000"
    assert [_] = spend_alerts(root)
  end
end
