defmodule Gatehouse.OpenSpec.SkillsNameTheCatalogTest do
  @moduledoc "`platform/FR-268/S3`: the shipped skills send an agent to the extension point catalog."
  use ExUnit.Case, async: true

  @skills Path.expand("../../../priv/claude_plugin/skills", __DIR__)

  defp steps(skill) do
    @skills
    |> Path.join("#{skill}/SKILL.md")
    |> File.read!()
    |> String.split(~r/\n(?=- |\d+\. |\n)/)
    |> Enum.map(&(&1 |> String.split() |> Enum.join(" ")))
  end

  @tag scenario: "platform/FR-268/S3"
  test "each skill names the catalog in its step before product code is written" do
    for skill <- ["lagrange-lane-protocol", "lagrange-orchestrator"] do
      step = Enum.find(steps(skill), &String.contains?(&1, "`mix gatehouse.tier --points`"))

      assert step, "#{skill} names no `mix gatehouse.tier --points` step"
      assert step =~ ~r/[Bb]efore (writing )?product code/, "#{skill}: #{step}"
    end
  end
end
