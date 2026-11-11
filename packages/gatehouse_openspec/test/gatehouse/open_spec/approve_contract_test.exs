defmodule Gatehouse.OpenSpec.ApproveContractTest do
  # protects: an approval refuses a change that has tasks and no contract to move, and names the fix (verification/FR-1187)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal "## Why\n\nA person names the work to start, and the reason is long enough to read.\n\n## What Changes\n\n- One thing changes.\n"
  @delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1187` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1187/S1}
  - **WHEN** asked
  - **THEN** it does
  """
  @tasks "## 1. Work\n\n- [ ] 1.1 Do the thing. {tokens: 1000}\n"
  @contract "scenarios:\n  - id: verification/FR-1187/S1\n    test: test/a_test.exs\n    app: demo\n"

  defp draft(root, id, files),
    do:
      change(
        root,
        id,
        Map.merge(%{"proposal.md" => @proposal, "specs/verification/spec.md" => @delta}, files)
      )

  defp status(root, id),
    do: File.read!(Path.join(root, "openspec/changes/#{id}/.openspec.yaml"))

  @tag scenario: "verification/FR-1187/S1"
  test "a change with tasks and no contract is refused, named, and stays a draft", %{
    tmp_dir: root
  } do
    config(root, proposed_contract: "proposed/contract.yaml")
    draft(root, "a", %{"tasks.md" => @tasks})
    draft(root, "b", %{"tasks.md" => @tasks, "proposed/contract.yaml" => @contract})

    assert {:ok, %{approved: ["b"], refused: [{"a", reason}]}} =
             Approve.approve(root, ~w(a b), actor: :person)

    assert reason =~ "proposed/contract.yaml"
    assert reason =~ "write"
    assert status(root, "a") == "status: draft\n"
  end

  @tag scenario: "verification/FR-1187/S2"
  test "a waiting contract and a skip_specs draft are approved", %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")
    draft(root, "a", %{"tasks.md" => @tasks, "proposed/contract.yaml" => @contract})

    change(root, "c", %{
      "proposal.md" => @proposal,
      "tasks.md" => @tasks,
      ".openspec.yaml" => "status: draft\nskip_specs: true\n"
    })

    assert {:ok, %{approved: approved, refused: refused}} =
             Approve.approve(root, ~w(a c), actor: :person)

    assert "a" in approved
    refute Enum.any?(refused, fn {_id, reason} -> reason =~ "proposed/contract.yaml" end)
  end
end
