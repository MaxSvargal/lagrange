defmodule Gatehouse.OpenSpec.ApproveGapsTest do
  # protects: verification/FR-12275, one refusal of `approve` names every gap of a draft
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @spec_delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1008` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1008/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  @contract """
  version: 1
  scenarios:
    - id: verification/FR-1008/S9
      test: a_test.exs
      app: demo
  """

  defp refused(root, files) do
    config(root,
      metric_from: "2026-11-01",
      proposed_contract: "proposed/contract.yaml",
      proposed_contract_dir: "proposed/contract"
    )

    put(
      root,
      "openspec/schemas/lagrange/templates/design.md",
      "## Forward review\n\n### Options\n\n<!-- Open with a door -->\n"
    )

    put(
      root,
      "openspec/changes/archive/2026-11-12-answer-forward-questions-before-approval/specs/v/spec.md",
      "x"
    )

    draft = %{
      ".openspec.yaml" => "schema: lagrange\nstatus: draft\ncreated: 2026-11-20\n",
      "proposal.md" =>
        "## Why\n\nA person names the work to start, and the reason is long enough to read.\n\n" <>
          "## What Changes\n\n- One thing changes.\n",
      "tasks.md" => "- [ ] 1.1 Do it\n",
      "specs/verification/spec.md" => @spec_delta
    }

    change(root, "a", Map.merge(draft, files))
    git_init(root)
    commit(root, "fixture")

    assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: fixes}} =
             Approve.approve(root, ["a"], actor: :person)

    {out, 0} = System.cmd("git", ~w(status --porcelain), cd: root)
    {reason, fixes, out}
  end

  @tag scenario: "verification/FR-12275/S1"
  test "one refusal names the metric, the proposed contract and the forward review",
       %{tmp_dir: root} do
    {reason, fixes, _} = refused(root, %{"proposed/contract.yaml" => @contract})

    assert fixes == ["approve.no_metric", "approve.proposed_contract", "approve.forward_review"]
    assert reason =~ "metric:"
    assert reason =~ "lists verification/FR-1008/S9"
    assert reason =~ "Forward review `Options` is missing"
  end

  @tag scenario: "verification/FR-12275/S2"
  test "a missing contract is named beside the metric, and nothing is written",
       %{tmp_dir: root} do
    {reason, fixes, written} = refused(root, %{})

    assert fixes == ["approve.no_metric", "approve.no_contract", "approve.forward_review"]
    assert reason =~ "verification/FR-1008/S1"
    assert written == ""
  end
end
