defmodule Gatehouse.OpenSpec.ClaudePlugin.TestKitSkillTest do
  @moduledoc """
  The plugin teaches an agent the test kit (`testing/FR-1566`): the
  `lagrange-test-kit` skill ships named, short and in English, with its six
  sections, each routing to a kit package's usage rules, and names only
  modules a package defines.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1566

  alias Gatehouse.OpenSpec.SkillChecks

  @skills Path.expand("../../priv/claude_plugin/skills", __DIR__)
  @packages Path.expand("../../..", __DIR__)
  @skill "lagrange-test-kit"
  @sections [
    "## Declarations the suites read",
    "## Derived suites",
    "## Helpers",
    "## Locks and ceilings",
    "## Replacing a hand test",
    "## Running the suites focused"
  ]
  @opts [
    phrases: ["write a test", "derived suite", "replace a hand test"],
    sections: @sections,
    packages: @packages
  ]

  defp copy(dir) do
    File.cp_r!(@skills, dir)
    Path.join([dir, @skill, "SKILL.md"])
  end

  defp section_body(text, heading) do
    [before, rest] = String.split(text, "\n" <> heading <> "\n", parts: 2)
    {before <> "\n" <> heading <> "\n", rest}
  end

  @tag scenario: "testing/FR-1566/S1"
  test "testing/FR-1566/S1 the skill ships with its six sections" do
    assert SkillChecks.failures(@skills, @skill, @opts) == []
    refute File.read!(Path.join([@skills, @skill, "SKILL.md"])) =~ "docs/agents/"
  end

  @tag scenario: "testing/FR-1566/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "testing/FR-1566/S2 a module the kits do not define fails", %{tmp_dir: dir} do
    file = copy(dir)
    third = Enum.at(@sections, 2)
    {head, rest} = section_body(File.read!(file), third)
    File.write!(file, head <> "- `Lagrange.Examples.Nowhere.run/1` proves nothing.\n" <> rest)

    assert SkillChecks.failures(dir, @skill, @opts) == [
             "lagrange-test-kit: names Lagrange.Examples.Nowhere, which no package defines"
           ]
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a section that routes to no usage-rules file fails naming it", %{tmp_dir: dir} do
    file = copy(dir)
    heading = "## Locks and ceilings"
    {head, rest} = section_body(File.read!(file), heading)
    [body, tail] = String.split(rest, ~r/^## /m, parts: 2)
    unrouted = Regex.replace(~r{\S*usage-rules\S*}, body, "the rules")
    File.write!(file, head <> unrouted <> "## " <> tail)

    assert SkillChecks.failures(dir, @skill, @opts) == [
             "lagrange-test-kit: section `## Locks and ceilings` names no usage-rules file"
           ]
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a missing section fails naming its heading", %{tmp_dir: dir} do
    file = copy(dir)
    File.write!(file, String.replace(File.read!(file), "## Helpers\n", "## Tools\n"))

    assert SkillChecks.failures(dir, @skill, @opts) == [
             "lagrange-test-kit: no section `## Helpers`"
           ]
  end
end
