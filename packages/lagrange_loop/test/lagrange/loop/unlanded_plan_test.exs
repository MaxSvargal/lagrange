# protects: coding-loop/FR-281 a plan run that did not land runs once per change text
defmodule Lagrange.Loop.UnlandedPlanTest do
  use Lagrange.Loop.Case, async: true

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

  defmodule GoneSession do
    @behaviour Lagrange.Loop.Agent
    alias Lagrange.Loop.Stand.ScriptedAgent

    def turn(%{resume: id}, _opts) when is_binary(id),
      do: {:error, "No conversation found with session ID: #{id}"}

    def turn(request, opts), do: ScriptedAgent.turn(request, opts)
  end

  @tag scenario: "coding-loop/FR-281/S3"
  test "a replan whose resumed session is gone goes on in a new session", %{dir: dir} do
    root =
      repo!(dir, %{"c" => unplanned()},
        config: "[plan_approval: :human, #{@models}]",
        openspec: "[proposed_contract: \"proposed/contract.yaml\"]"
      )

    note = %{"done" => "planned the lot task", "fragile" => "the lot size", "next" => "split it"}

    {{:ok, :converged, _}, _} =
      run_plan(root, "c", [%{write: plan_files("c"), calls: [60_000], note: note}])

    revised = %{"openspec/changes/c/design.md" => "# Design\n\nRevised.\n"}

    {{:ok, :converged, loop}, script} =
      run_plan(root, "c", [%{write: revised}], agent: GoneSession)

    [fresh] = Lagrange.Loop.Stand.ScriptedAgent.requests(script)
    assert fresh.resume == nil
    assert fresh.prompt =~ "planned the lot task"
    assert [_] = events(loop, "harness_fault")
  end
end
