defmodule Gatehouse.OpenSpec.ClaudePlugin.LanePushSkillTest do
  @moduledoc """
  The shipped skills end a lane with `mix gatehouse.lane.push`
  (`coding-loop/FR-496`): the lane protocol names it as the requested push
  and keeps every other push forbidden, and the orchestrator's lane
  reference never tells the orchestrator to push a lane branch by hand.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-496

  @skills Path.expand("../../priv/claude_plugin/skills", __DIR__)

  defp read(path), do: File.read!(Path.join(@skills, path))

  @tag scenario: "coding-loop/FR-496/S1"
  test "coding-loop/FR-496/S1 the lane protocol ends a lane with the push command" do
    skill = read("lagrange-lane-protocol/SKILL.md")
    handback = read("lagrange-lane-protocol/references/handback.md")

    for text <- [skill, handback], do: assert(text =~ "mix gatehouse.lane.push")
    flat = String.replace(skill, ~r/\s+/, " ")
    assert flat =~ ~r/requested push/i
    assert flat =~ ~r/every other push|any other push/i
    assert flat =~ "never a force"
    assert flat =~ "never a branch delete on a remote"
    refute skill =~ "Pushing is a person's act"
    assert length(String.split(skill, "\n")) < 200
    refute skill =~ ~r/\p{Cyrillic}/u
  end

  @tag scenario: "coding-loop/FR-496/S2"
  test "coding-loop/FR-496/S2 the orchestrator's lane reference does not push a lane by hand" do
    lanes = read("lagrange-orchestrator/references/lanes.md")

    assert lanes =~ "mix gatehouse.lane.push"
    assert lanes =~ "mix gatehouse.lane.report"

    for line <- String.split(lanes, "\n") do
      refute line =~ ~r/run\s+`?git(\s+-C\s+\S+)?\s+push/i,
             "lanes.md tells the orchestrator to push by hand: #{line}"
    end
  end
end
