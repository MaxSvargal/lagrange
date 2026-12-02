defmodule Gatehouse.OpenSpec.ClaudePlugin.OrchestratorRoomTest do
  @moduledoc "`coding-loop/FR-619`: the shipped orchestrator skill asks for room before it spawns a local agent."
  use ExUnit.Case, async: true

  # guards: priv/claude_plugin
  # protects: coding-loop/FR-619

  @skill Path.expand(
           "../../priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md",
           __DIR__
         )

  # The skill's text outside fenced blocks, one rule item or paragraph per entry.
  defp prose(text) do
    text
    |> String.split("\n")
    |> Enum.reduce({[], false}, fn line, {kept, fenced} ->
      cond do
        String.starts_with?(String.trim_leading(line), "```") -> {kept, not fenced}
        fenced -> {kept, fenced}
        true -> {[line | kept], fenced}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
    |> Enum.join("\n")
    |> String.split(~r/\n(?=\s*\d+\. |\s*- |\n)/)
    |> Enum.map(&(&1 |> String.split() |> Enum.join(" ")))
  end

  defp failures(text) do
    rule =
      Enum.find(prose(text), fn item ->
        item =~ "mix gatehouse.heavy room --running" and item =~ "75" and
          item =~ ~r/never stop/i
      end)

    if rule,
      do: [],
      else: [
        "lagrange-orchestrator: no spawn rule outside a fence naming " <>
          "`mix gatehouse.heavy room --running`, 75 as the hold and never stopping a running agent"
      ]
  end

  @rule """
  Before each local spawn run `mix gatehouse.heavy room --running N`; on exit 75
  spawn none, and never stop, pause or renice a running agent for load.
  """

  @tag scenario: "coding-loop/FR-619/S1"
  test "the skill carries the spawn rule" do
    text = File.read!(@skill)
    assert failures(text) == []

    [rule] =
      Enum.filter(prose(text), &(&1 =~ "mix gatehouse.heavy room --running"))

    assert rule =~ "ten minutes"
    assert rule =~ "hands back"
    assert rule =~ ~r/ceiling.*seat/
  end

  @tag scenario: "coding-loop/FR-619/S2"
  test "a rule moved into an example is not counted" do
    fenced = "# Skill\n\n## Parallel work\n\n```\n" <> @rule <> "```\n"

    assert failures(fenced) == [
             "lagrange-orchestrator: no spawn rule outside a fence naming " <>
               "`mix gatehouse.heavy room --running`, 75 as the hold and never stopping a running agent"
           ]

    assert failures("# Skill\n\n" <> @rule) == []
  end
end
