defmodule Gatehouse.OpenSpec.ApplySkillDecidesTest do
  # protects: the shipped openspec-apply-change skill never tells a coder to pause and wait
  # for guidance: it decides, records the choice in the closing note and goes on, and a
  # turn ends with an edit or a blocked note with its kind (coding-loop/FR-10017)
  use ExUnit.Case, async: true

  @skill Path.expand("../usage-rules/skills/openspec-apply-change/SKILL.md", __DIR__)

  test "the apply skill decides and goes on instead of waiting for guidance" do
    text = File.read!(@skill)

    refute text =~
             ~r/wait for guidance|ask for clarification|pause and ask|What would you like to do/i

    assert text =~ "decide, record the choice in the closing note, go on"
    assert text =~ "ends with an edit or a `blocked` note with its `kind`"
  end
end
