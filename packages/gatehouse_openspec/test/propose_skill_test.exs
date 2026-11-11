defmodule Gatehouse.OpenSpec.ProposeSkillTest do
  # protects: the shipped openspec-propose skill tells an agent to write proposed/contract.yaml for a change with tasks (verification/FR-1187)
  use ExUnit.Case, async: true

  @skill Path.expand("../usage-rules/skills/openspec-propose/SKILL.md", __DIR__)

  @tag scenario: "verification/FR-1187/S3"
  test "the propose skill always writes proposed/contract.yaml for a change with tasks" do
    text = File.read!(@skill)

    assert text =~ ~r/always write `proposed\/contract\.yaml`/i
    assert text =~ "status draft"
  end
end
