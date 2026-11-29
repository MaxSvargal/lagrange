defmodule Gatehouse.OpenSpec.DraftIdsInstructionTest do
  use ExUnit.Case, async: true

  @package Path.expand("../../..", __DIR__)

  @tag scenario: "verification/FR-1381/S1"
  test "the drafting text names id_next and --claim" do
    schema = File.read!(Path.join(@package, "priv/openspec/schemas/lagrange/schema.yaml"))
    [_, after_specs] = String.split(schema, "  - id: specs\n", parts: 2)
    [specs, _] = String.split(after_specs, "  - id: design\n", parts: 2)
    skill = File.read!(Path.join(@package, "usage-rules/skills/openspec-propose/SKILL.md"))

    for {name, text} <- [specs_instruction: specs, propose_skill: skill] do
      assert text =~ "mix gatehouse.openspec.id_next", "#{name} names no id_next"
      assert text =~ "--claim", "#{name} names no --claim"
    end
  end
end
