defmodule LagrangeWebKit.UiMethodSkillTest do
  use ExUnit.Case, async: true

  @package Path.expand("../..", __DIR__)
  @skill Path.join(@package, "usage-rules/skills/ui-method/SKILL.md")

  @tag scenario: "platform/FR-276/S1"
  test "the package ships the ui-method skill where usage_rules syncs package skills from" do
    assert "---\nname: ui-method\ndescription: " <> _ = File.read!(@skill)
    assert "usage-rules" in Mix.Project.config()[:package][:files]
  end

  @tag scenario: "platform/FR-276/S2"
  test "the skill names roles and sends the reader to the product's own names" do
    text = File.read!(@skill)

    for command <- ["mix gatehouse.kit", "mix usage_rules.docs <TypeModule>"],
        do: assert(text =~ command)

    refute text =~ ~r/\bax-\d|text-foreground|bg-card|Type\.at/
  end
end
