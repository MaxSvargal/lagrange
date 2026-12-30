defmodule Gatehouse.OpenSpec.ClaudePlugin.LaneCommandsSkillTest do
  @moduledoc """
  The shipped skills start, read and remove a lane with the lane commands
  (`coding-loop/FR-154`): the orchestrator's lane reference and the
  reviewer's landing name them and never a bare `git worktree` add or
  remove, and the lane protocol notes each decision, question, base
  finding and blocker as it arises.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-154
  # protects: landing/FR-013

  @skills Path.expand("../../priv/claude_plugin/skills", __DIR__)

  defp read(path), do: File.read!(Path.join(@skills, path))

  @tag scenario: "coding-loop/FR-154/S1"
  test "coding-loop/FR-154/S1 the orchestrator's lane reference and the landing use the lane commands" do
    lanes = read("lagrange-orchestrator/references/lanes.md")
    landing = read("lagrange-reviewer/references/landing.md")

    for command <- [
          "mix gatehouse.lane.new",
          "mix gatehouse.lane.report",
          "mix gatehouse.lane.done"
        ] do
      assert lanes =~ command, "lanes.md does not name `#{command}`"
    end

    assert landing =~ "mix gatehouse.lane.report"
    assert landing =~ "mix gatehouse.lane.done"
    assert lanes =~ ~r/never resume a lane (only )?to (obtain|get|ask for) its report/i

    for {name, text} <- [{"lanes.md", lanes}, {"landing.md", landing}],
        line <- String.split(text, "\n") do
      refute line =~ ~r/git(\s+-C\s+\S+)?\s+worktree\s+(add|remove)/,
             "#{name} holds a bare worktree line: #{line}"
    end
  end

  @tag scenario: "landing/FR-013/S1"
  test "landing/FR-013/S1 a line that names the platform's landing task names the product's too" do
    tasks = Path.expand("../../../../ops/lib/mix/tasks", __DIR__)

    for task <- ~w(ship land),
        do: assert(File.regular?(Path.join(tasks, "lagrange.#{task}.ex")), "no lagrange.#{task}")

    bare =
      for file <- Path.wildcard(Path.join(@skills, "**/*.md")),
          {line, n} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          line =~ ~r/mix lagrange\.(ship|land)\b/,
          not (line =~ "mix gatehouse.hotfix.land"),
          do: "#{Path.relative_to(file, @skills)}:#{n}: #{line}"

    assert bare == []
  end

  @tag scenario: "coding-loop/FR-154/S2"
  test "coding-loop/FR-154/S2 the lane protocol notes as it goes and keeps its size" do
    skill = read("lagrange-lane-protocol/SKILL.md")
    handback = read("lagrange-lane-protocol/references/handback.md")

    for text <- [skill, handback] do
      assert text =~ "mix gatehouse.lane.note"

      for kind <- ~w(decision question base-finding blocker),
          do: assert(text =~ "`#{kind}`", "the lane protocol does not name the kind #{kind}")
    end

    assert skill =~ ~r/summary of the report, not its only copy/
    assert length(String.split(skill, "\n")) < 200

    for text <- [skill, handback], do: refute(text =~ ~r/\p{Cyrillic}/u)
  end
end
