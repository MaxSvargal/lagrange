defmodule Gatehouse.OpenSpec.ClaudePlugin.LanePushSkillTest do
  @moduledoc """
  The shipped skills end a lane with `mix gatehouse.lane.push`
  (`coding-loop/FR-496`): the lane protocol names it as the requested push
  and keeps every other push forbidden, and the orchestrator's lane
  reference never tells the orchestrator to push a lane branch by hand.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-496, gates/FR-082, gates/FR-083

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

  test "the skills name the cheap hand-back as the lane's checks, and no list of their own" do
    for path <-
          ~w(lagrange-lane-protocol/SKILL.md lagrange-lane-protocol/references/handback.md
                   lagrange-orchestrator/references/lanes.md lagrange-reviewer/references/checks.md) do
      text = read(path)
      assert text =~ "mix gatehouse.handback --cheap", path
      refute text =~ "mix gatehouse.openspec.check", path
    end

    assert "lagrange-lane-protocol/SKILL.md" |> read() |> String.replace(~r/\s+/, " ") =~
             "`mix gatehouse.lane.push` refuses a head without its green verdict"
  end
end
