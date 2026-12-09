defmodule Gatehouse.OpenSpec.ApproveTierTest do
  # protects: verification/FR-9145 an approval writes each open task's tier marker in its commit
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  @spec_delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1008` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1008/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  @tag scenario: "verification/FR-9145/S2"
  test "approval writes a tier marker on each task in its commit", %{tmp_dir: root} do
    config(root, [])

    change(root, "a", %{
      "proposal.md" => @proposal,
      "specs/verification/spec.md" => @spec_delta,
      "tasks.md" =>
        "## 1. Work\n\n- [ ] 1.1 {tokens: 10} Update `docs/a.md`.\n" <>
          "- [ ] 1.2 {tokens: 10} Write `verification/FR-1008/S1` in `lib/a.ex`.\n"
    })

    git_init(root)
    commit(root, "fixture")

    assert {:ok, %{approved: ["a"], commit: sha}} =
             Approve.approve(root, ["a"], commit: true, actor: :person)

    {held, 0} = System.cmd("git", ["show", "#{sha}:openspec/changes/a/tasks.md"], cd: root)
    assert held =~ "- [ ] 1.1 {tokens: 10} Update `docs/a.md`. {tier: mechanical}\n"
    assert held =~ "in `lib/a.ex`. {tier: standard}\n"

    {yaml, 0} = System.cmd("git", ["show", "#{sha}:openspec/changes/a/.openspec.yaml"], cd: root)
    assert yaml =~ "status: approved"
  end
end
