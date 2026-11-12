# protects: coding-loop/FR-280 the watch plans a change once while its plan run waits on an answer
defmodule Lagrange.Loop.ParkedPlanTest do
  use Lagrange.Loop.Case, async: false

  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"

  @tag scenario: "coding-loop/FR-280/S1"
  test "a change whose plan run is parked is not planned again and waits naming the run",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => unplanned("status: approved\n")},
        config: "[plan_approval: :auto, session_tokens: 220_000, #{@models}]",
        openspec: "[validate: [\"true\"]]"
      )

    {{:ok, :waiting, loop}, _} = run_plan(root, "c", [%{calls: [{223_872, []}]}])
    [run] = runs(loop)
    assert run.state == :waiting
    id = String.slice(run.id, 0, 8)

    decision = tick(root)
    again = tick(root)

    assert decision.plan == []
    assert again.plan == []
    refute_received {:started, "plan", _, _}
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "plan run #{id} waits on an answer"
  end
end
