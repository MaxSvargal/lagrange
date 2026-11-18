defmodule Lagrange.Engine.Roles.ToolLabelsTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Roles.PromptSections

  @tag subject: "Lagrange.Engine.Roles.PromptSections.tool_labels/2"
  test "the labels section names the run's language and says the examples are not it" do
    russian = PromptSections.tool_labels(nil, "ru")

    assert russian =~ "or Russian when their request does not show one"
    assert russian =~ "never in English unless that is their language"
  end

  @tag subject: "Lagrange.Engine.Roles.PromptSections.tool_labels/0"
  test "without a locale the labels follow the request's language alone" do
    text = PromptSections.tool_labels()

    assert text =~ "the language of their request."
    refute text =~ "when their request does not show one"
  end
end
