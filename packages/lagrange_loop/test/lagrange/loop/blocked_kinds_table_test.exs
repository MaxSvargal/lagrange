# protects: coding-loop/FR-10017 - the closing-note schema, the coder prompt and the lane protocol name the blocked kinds
# and what is never a blocker from one table.
defmodule Lagrange.Loop.BlockedKindsTableTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Blocked

  @skill Path.expand(
           "../../../../gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md",
           __DIR__
         )

  test "the schema enum, the prompt and the protocol hold every row of the table" do
    rows = Blocked.table()
    kinds = for {class, name, _} <- rows, class in ["wait", "escalation"], do: name

    assert Blocked.kinds() == kinds

    assert get_in(Lagrange.Loop.Prompt.note_schema(), [
             "properties",
             "blocked",
             "properties",
             "kind",
             "enum"
           ]) == kinds

    skill = File.read!(@skill)
    system = Lagrange.Loop.Prompt.system()

    for {_class, name, gloss} <- rows, text <- [system, skill] do
      if name in kinds,
        do: assert(text =~ "`#{name}`" <> if(gloss == "", do: "", else: " (#{gloss})"), name),
        else: assert(text =~ gloss, name)
    end
  end
end
