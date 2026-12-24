defmodule Ops.SkillNamesTest do
  @moduledoc """
  `verification/FR-1060`: every loop tool, mix task, skill name and
  `references/` file a `lagrange-*` skill of the plugin names exists.
  """
  use ExUnit.Case, async: true
  # guards: packages/gatehouse_openspec/priv/claude_plugin/skills

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../..", __DIR__)
  @package Path.join(@root, "packages/gatehouse_openspec")
  @skills Path.join(@package, "priv/claude_plugin/skills")
  @openspec_skills Path.join(@package, "usage-rules/skills")

  defp failures(skills),
    do: Ops.SkillNames.plugin_failures([skills, @openspec_skills], @root, Ops.NoLoopServerBuilt)

  defp copy(dir) do
    target = Path.join(dir, "skills")
    File.cp_r!(@skills, target)
    target
  end

  defp edit(skills, rel, fun) do
    path = Path.join(skills, rel)
    File.write!(path, fun.(File.read!(path)))
  end

  @tag scenario: "verification/FR-1060/S1"
  test "a reference in another skill, named in prose, is looked up in that skill",
       %{tmp_dir: dir} do
    skills = copy(dir)

    edit(
      skills,
      "lagrange-lane-protocol/SKILL.md",
      &(&1 <> "\nSee skill `lagrange-reviewer`, `references/merge.md`.\n")
    )

    assert failures(skills) == [
             "lagrange-lane-protocol: lagrange-reviewer/references/merge.md named in SKILL.md does not exist"
           ]
  end

  @tag scenario: "verification/FR-1060/S1"
  test "a reference the skill names that does not exist fails naming it and the skill",
       %{tmp_dir: dir} do
    skills = copy(dir)
    edit(skills, "lagrange-reviewer/SKILL.md", &(&1 <> "\nThen `references/merge.md`.\n"))

    assert failures(skills) == [
             "lagrange-reviewer: lagrange-reviewer/references/merge.md named in SKILL.md does not exist"
           ]
  end

  @tag scenario: "verification/FR-1060/S2"
  test "a mistyped mix task in a reference fails naming the task and the file", %{tmp_dir: dir} do
    skills = copy(dir)

    edit(
      skills,
      "lagrange-lane-protocol/references/handback.md",
      &String.replace(&1, "gatehouse.openspec.task_commit", "gatehouse.openspec.task_comit")
    )

    assert [failure] = failures(skills)
    assert failure =~ "lagrange-lane-protocol: mix task `gatehouse.openspec.task_comit`"
    assert failure =~ "named in references/handback.md"
  end

  test "a mix task a package defines but ops does not load passes, its misspelling fails",
       %{tmp_dir: dir} do
    assert Mix.Task.get("lagrange.examples.write") == nil
    skills = copy(dir)

    edit(
      skills,
      "lagrange-reviewer/SKILL.md",
      &(&1 <> "\nRun `mix lagrange.examples.write`, never `mix lagrange.examples.wirte`.\n")
    )

    assert [failure] = failures(skills)
    assert failure =~ "lagrange-reviewer: mix task `lagrange.examples.wirte`"
  end

  test "a skill name no skill directory holds fails, and an MCP server's name passes",
       %{tmp_dir: dir} do
    skills = copy(dir)
    edit(skills, "lagrange-reviewer/SKILL.md", &(&1 <> "\nLoad `lagrange-reveiwer` first.\n"))

    assert failures(skills) == [
             "lagrange-reviewer: skill `lagrange-reveiwer` named in SKILL.md is no skill directory of the plugin"
           ]
  end

  test "a host command a lagrange_host role ships passes, and a mistyped one fails",
       %{tmp_dir: dir} do
    skills = copy(dir)

    edit(
      skills,
      "lagrange-reviewer/SKILL.md",
      &(&1 <> "\nRun `lagrange-rehearse`, then `lagrange-prepsh`.\n")
    )

    assert failures(skills) == [
             "lagrange-reviewer: skill `lagrange-prepsh` named in SKILL.md is no skill directory of the plugin"
           ]
  end

  test "another skill's reference resolves beside that skill", %{tmp_dir: dir} do
    skills = copy(dir)
    File.rm!(Path.join(skills, "lagrange-reviewer/references/landing.md"))

    failures = failures(skills)

    assert "lagrange-orchestrator: lagrange-reviewer/references/landing.md named in references/lanes.md does not exist" in failures

    assert "lagrange-reviewer: lagrange-reviewer/references/landing.md named in SKILL.md does not exist" in failures
  end

  @tag scenario: "verification/FR-1060/S3"
  test "the shipped lagrange skills pass" do
    skills = for s <- File.ls!(@skills), String.starts_with?(s, "lagrange-"), do: s

    assert Enum.sort(skills) ==
             ~w(lagrange-lane-protocol lagrange-orchestrator lagrange-reviewer lagrange-strategist lagrange-test-kit)

    assert failures(@skills) == []
  end
end
