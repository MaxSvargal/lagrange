defmodule Gatehouse.SkillBudgetTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SkillBudget

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp router(dir),
    do: put(dir, ".gatehouse.exs", ~s([skill_budget: [router: ".claude/skills/axonn/SKILL.md"]]))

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

    @tag subject: "Gatehouse.SkillBudget/descriptions-within-ceiling"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "model-invoked descriptions past the ceiling are named; typed ones are free", %{
      tmp_dir: dir
    } do
      router(dir)
      skill(dir, "axonn", 900, true)
      skill(dir, "big", 560, false)
      skill(dir, "typed", 900, true)

      File.write!(
        Path.join(dir, ".claude/skills/axonn/SKILL.md"),
        "---\ndescription: r\ndisable-model-invocation: true\n---\ntyped\n",
        [:append]
      )

      assert SkillBudget.findings(dir) == []

      skill(dir, "one-more", 1, false)

      assert [%{message: "model-invoked descriptions total 561 words" <> _}] =
               SkillBudget.findings(dir)
    end

    @tag subject: "Gatehouse.SkillBudget/router-names-typed-skills"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a typed skill the router does not name, and a model-invoked router, are named", %{
      tmp_dir: dir
    } do
      router(dir)
      skill(dir, "axonn", 3, false)
      skill(dir, "hidden", 3, true)

      assert [unlisted, router] = SkillBudget.findings(dir)
      assert unlisted.file == ".claude/skills/hidden/SKILL.md"
      assert router.file == ".claude/skills/axonn/SKILL.md"
    end
  end
end
