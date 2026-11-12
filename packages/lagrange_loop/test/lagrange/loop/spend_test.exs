# protects: coding-loop/FR-282 every end of a task counts, and a change that spends without closing a task is held
defmodule Lagrange.Loop.SpendTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Store.Event

  defp event!(root, change, kind, data) do
    Ash.create!(Event, %{repo_root: root, change: change, kind: kind, data: data},
      action: :record
    )
  end

  @tag scenario: "coding-loop/FR-282/S1"
  test "ten parks of one task in ten runs hold the change's stream", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    for _ <- 1..10,
        do: event!(root, "c", "verdict", %{"task" => "plan", "verdict" => "waiting"})

    decision = tick(root)

    assert decision.start == []
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "parks 1.0 of its last 10 tasks"
  end

  defp spent!(root, change) do
    event!(root, change, "closed", %{"task" => "0.1"})
    for _ <- 1..2, do: event!(root, change, "turn", %{"input" => 300_000, "output" => 50_000})
  end

  defp spend_alerts(root), do: Enum.filter(Lagrange.Loop.Inbox.items(root), &(&1.kind == "spend"))

  @tag scenario: "coding-loop/FR-282/S2"
  test "a change over its spend is held once and starts no turn", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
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
    assert {:ok, :converged, _} = elem(run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}]), 0)
  end
end
