# protects: coding-loop/FR-281 a plan run that did not land runs once per change text
defmodule Lagrange.Loop.UnlandedPlanTest do
  use Lagrange.Loop.Case, async: false

  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"

  defp stalled_plan(dir) do
    root =
      repo!(dir, %{"c" => unplanned("status: approved\n")},
        config: "[plan_approval: :auto, session_tokens: 220_000, #{@models}]",
        openspec: "[validate: [\"true\"]]"
      )

    {{:ok, :stalled, loop}, _} = run_plan(root, "c", [%{write: %{"lib/x.ex" => "x\n"}}, %{}])
    {root, loop}
  end

  @tag scenario: "coding-loop/FR-281/S1"
  test "a stalled plan run is not planned again on the same change text", %{dir: dir} do
    {root, loop} = stalled_plan(dir)
    id = String.slice(loop.id, 0, 8)

    decision = tick(root)
    again = tick(root)

    assert decision.plan == []
    assert again.plan == []
    refute_received {:started, "plan", _, _}
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "plan run #{id}"
    assert reason =~ "openspec/changes/c/"
  end

  @tag scenario: "coding-loop/FR-281/S2"
  test "a commit that edits the change's text releases it", %{dir: dir} do
    {root, _loop} = stalled_plan(dir)
    assert tick(root).plan == []

    proposal = Path.join(root, "openspec/changes/c/proposal.md")
    File.write!(proposal, File.read!(proposal) <> "\nMore context.\n")
    git!(root, ["commit", "-q", "-am", "c: more context"])

    assert tick(root).plan == ["c"]
  end
end
