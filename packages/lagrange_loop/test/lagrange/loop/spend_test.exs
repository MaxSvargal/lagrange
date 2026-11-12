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
end
