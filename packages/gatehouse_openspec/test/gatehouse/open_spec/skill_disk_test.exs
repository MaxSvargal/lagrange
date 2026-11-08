defmodule Gatehouse.OpenSpec.SkillDiskTest do
  use ExUnit.Case, async: true
  # guards: priv/claude_plugin skills, testing/FR-1061

  @skills Path.expand("../../../priv/claude_plugin/skills", __DIR__)

  defp skill_file(skill, name), do: File.read!(Path.join([@skills, skill, "references", name]))

  defp section(text, heading) do
    [_, rest] = String.split(text, heading, parts: 2)
    rest |> String.split(~r/\n## /, parts: 2) |> hd()
  end

  test "testing/FR-1061/S1: lanes.md and the landing clean-up name the prune" do
    lanes = skill_file("lagrange-orchestrator", "lanes.md")
    landing = skill_file("lagrange-reviewer", "landing.md")

    assert section(lanes, "\nPass: land") =~ "mix gatehouse.lanes.prune"
    assert section(landing, "## 6. Clean up") =~ "mix gatehouse.lanes.prune"
  end

  test "testing/FR-1061/S2: the lane-start steps run the disk check before the worktree" do
    start = section(skill_file("lagrange-orchestrator", "lanes.md"), "## Start lanes")

    assert start =~ ~r/mix gatehouse\.disk prepush.*(?:75|wait)/s
    [before_check, _] = String.split(start, "mix gatehouse.disk", parts: 2)
    refute before_check =~ "a new worktree"
  end
end
