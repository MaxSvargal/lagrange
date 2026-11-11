defmodule Gatehouse.OpenSpec.GuardsTest do
  # protects: the guards a spec delta modifies or removes are read from openspec/guards.txt by exact id (verification/FR-1188)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Guards, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  defp delta(verb, id) do
    """
    ## #{verb} Requirements

    ### Requirement: `#{id}` - a thing

    The system SHALL do a thing.

    #### Scenario: it does {##{id}/S1}
    - **WHEN** asked
    - **THEN** it does
    """
  end

  defp draft(root, name, verb, id) do
    change(root, name, %{
      "proposal.md" => @proposal,
      "specs/verification/spec.md" => delta(verb, id)
    })
  end

  defp touched(root, name) do
    tree = Tree.load(root)
    Guards.touched(root, Enum.find(tree.changes, &(&1.id == name)))
  end

  @tag scenario: "verification/FR-1188/S3"
  test "a delta outside the list or only adding touches no guard", %{tmp_dir: root} do
    put(root, "openspec/guards.txt", "verification/FR-1002\nverification/FR-1003\n")
    draft(root, "unlisted", "MODIFIED", "verification/FR-10021")
    draft(root, "added", "ADDED", "verification/FR-1002")

    assert touched(root, "unlisted") == []
    assert touched(root, "added") == []
  end

  @tag scenario: "verification/FR-1188/S3"
  test "a modified or removed listed requirement is a guard, an ADDED one beside it is not",
       %{tmp_dir: root} do
    put(root, "openspec/guards.txt", "verification/FR-1002\nverification/FR-1003\n# note\n\n")
    draft(root, "modifies", "MODIFIED", "verification/FR-1002")
    draft(root, "removes", "REMOVED", "verification/FR-1003")

    assert touched(root, "modifies") == ["verification/FR-1002"]
    assert touched(root, "removes") == ["verification/FR-1003"]
  end

  @tag scenario: "verification/FR-1188/S3"
  test "without openspec/guards.txt no requirement is a guard", %{tmp_dir: root} do
    draft(root, "modifies", "MODIFIED", "verification/FR-1002")
    assert touched(root, "modifies") == []
  end
end
