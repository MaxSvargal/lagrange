defmodule Gatehouse.SkillBudgetTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SkillBudget

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp router(dir),
    do: put(dir, ".gatehouse.exs", ~s([skill_budget: [router: ".claude/skills/acme/SKILL.md"]]))

  describe "the skill budget" do
    defp skill(dir, name, words, typed?) do
      typed = if typed?, do: "disable-model-invocation: true\n", else: ""
      description = Enum.map_join(1..words, " ", fn _ -> "w" end)

      put(
        dir,
        ".claude/skills/#{name}/SKILL.md",
        "---\nname: #{name}\ndescription: #{description}\n#{typed}---\nbody\n"
      )
    end

    @tag scenario: "verification/FR-9169/S1"
    @tag subject: ["Gatehouse.SkillBudget/descriptions-within-ceiling", "verification/FR-9169/S1"]
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "model-invoked descriptions past the ceiling are named; typed ones are free", %{
      tmp_dir: dir
    } do
      router(dir)
      skill(dir, "acme", 900, true)
      skill(dir, "big", 560, false)
      skill(dir, "typed", 900, true)

      File.write!(
        Path.join(dir, ".claude/skills/acme/SKILL.md"),
        "---\ndescription: r\ndisable-model-invocation: true\n---\ntyped\n",
        [:append]
      )

      assert SkillBudget.findings(dir) == []

      skill(dir, "one-more", 1, false)

      assert [finding] = SkillBudget.findings(dir)
      assert finding.message =~ "561 words, past 560"
      refute Gatehouse.Finding.blocks?(finding, Gatehouse.Check.blocking?(SkillBudget))
    end

    @tag scenario: "verification/FR-9169/S2"
    @tag subject: ["Gatehouse.SkillBudget/router-names-typed-skills", "verification/FR-9169/S2"]
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a typed skill the router does not name, and a model-invoked router, are named", %{
      tmp_dir: dir
    } do
      router(dir)
      skill(dir, "acme", 3, false)
      skill(dir, "hidden", 3, true)

      skill(dir, "large", 560, false)
      assert [size, unlisted, router] = SkillBudget.findings(dir)
      blocks = Gatehouse.Check.blocking?(SkillBudget)
      refute Gatehouse.Finding.blocks?(size, blocks)
      assert Gatehouse.Finding.blocks?(unlisted, blocks)
      assert Gatehouse.Finding.blocks?(router, blocks)
      assert unlisted.file == ".claude/skills/hidden/SKILL.md"
      assert router.file == ".claude/skills/acme/SKILL.md"
    end
  end
end
