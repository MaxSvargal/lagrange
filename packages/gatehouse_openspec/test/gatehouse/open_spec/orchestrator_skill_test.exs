defmodule Gatehouse.OpenSpec.OrchestratorSkillTest do
  # protects: coding-loop/FR-435 the shipped orchestrator skill reads an idle
  # host first in its cycle and reports the minutes it sat idle.
  use ExUnit.Case, async: true

  @skill Path.expand(
           "../../../priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md",
           __DIR__
         )

  # The numbered steps of the skill's cycle, in order, each on one line.
  defp steps(text) do
    [_, cycle] = String.split(text, "\n## The cycle\n", parts: 2)
    [cycle | _] = String.split(cycle, "\n## ", parts: 2)

    ~r/^\d+\. (.*?)(?=^\d+\. |\n\n|\z)/ms
    |> Regex.scan(cycle, capture: :all_but_first)
    |> Enum.map(fn [step] -> step |> String.split() |> Enum.join(" ") end)
  end

  @tag scenario: "coding-loop/FR-435/S2"
  test "the skill's cycle starts with it" do
    text = File.read!(@skill)
    assert [first | rest] = steps(text)

    assert first =~ "`host_idle`"
    assert first =~ "`answer --cause ID TEXT`"
    assert first =~ "standing grant"
    assert first =~ "question batch"
    refute Enum.any?(rest, &(&1 =~ "`host_idle`"))
    assert Enum.any?(rest, &(&1 =~ "`idle_parked_minutes`"))
  end
end
