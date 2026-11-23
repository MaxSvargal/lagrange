defmodule Gatehouse.OpenSpec.ApproveDeriveTest do
  # protects: approval derives a missing proposed contract from the change (verification/FR-1395)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal "## Why\n\nA person names the work to start, and the reason is long enough to read.\n\n## What Changes\n\n- One thing changes.\n"
  @yaml "status: draft\nlevel: process\n"

  defp delta(ids) do
    scenarios =
      Enum.map_join(ids, "\n", &"#### Scenario: it does #{&1} {##{&1}}\n- **THEN** it does\n")

    "## ADDED Requirements\n\n### Requirement: `verification/FR-9001` a thing\n\nThe system SHALL do a thing.\n\n" <>
      scenarios
  end

  defp tasks(names) do
    "## 1. Work\n\n- [ ] 1.1 Write #{names}. {tokens: 1000}\n" <>
      "  Verify: `mix test test/demo_test.exs` from packages/demo passes.\n" <>
      "- [ ] 1.2 Gates. {tokens: 10}\n"
  end

  defp draft(root, ids, names) do
    config(root, proposed_contract: "proposed/contract.yaml")

    change(root, "a", %{
      ".openspec.yaml" => @yaml,
      "proposal.md" => @proposal,
      "specs/verification/spec.md" => delta(ids),
      "tasks.md" => tasks(names)
    })
  end

  @s1 "verification/FR-9001/S1"
  @s2 "verification/FR-9001/S2"

  @tag scenario: "verification/FR-1395/S1"
  test "a change with placeable scenarios is approved with a derived contract", %{tmp_dir: root} do
    draft(root, [@s1, @s2], "`#{@s1}` and `S2`")

    out =
      capture_io(fn ->
        assert {:ok, %{approved: ["a"], refused: []}} =
                 Approve.approve(root, ["a"], actor: :person)
      end)

    contract = File.read!(Path.join(root, "openspec/changes/a/contract.yaml"))
    assert contract =~ "level: process"
    assert contract =~ "id: #{@s1}\n    test: test/demo_test.exs\n    app: demo"
    assert contract =~ "id: #{@s2}\n    test: test/demo_test.exs\n    app: demo"
    assert out =~ @s1
  end

  @tag scenario: "verification/FR-1395/S2"
  test "an unplaced scenario is named and the change stays unapproved", %{tmp_dir: root} do
    draft(root, [@s1, @s2], "`#{@s1}`")

    capture_io(fn ->
      assert {:ok, %{approved: [], refused: [{"a", reason}]}} =
               Approve.approve(root, ["a"], actor: :person)

      assert reason =~ @s2
      refute reason =~ "#{@s1},"
    end)

    derived = File.read!(Path.join(root, "openspec/changes/a/proposed/contract.yaml"))
    assert derived =~ @s1
    refute derived =~ @s2
    assert File.read!(Path.join(root, "openspec/changes/a/.openspec.yaml")) =~ "status: draft"
  end
end
