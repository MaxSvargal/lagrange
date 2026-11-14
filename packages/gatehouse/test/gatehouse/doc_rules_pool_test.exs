# protects: verification/FR-1091/S1 S2 - a glob row is one limit for every doc it matches
defmodule Gatehouse.DocRulesPoolTest do
  use ExUnit.Case, async: true

  import Gatehouse.DocsRepo, only: [lane!: 2, sized: 1]

  alias Gatehouse.{DocRules, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @pool "docs/agents/testing*.md 58110"
  @sizes %{
    "fixtures" => 10_000,
    "runs" => 8_000,
    "tiers" => 7_000,
    "practices" => 9_000,
    "doubles" => 6_827,
    "names" => 6_000,
    "mutation" => 6_000
  }

  defp docs do
    for {name, size} <- @sizes, into: %{}, do: {"docs/agents/testing-#{name}.md", sized(size)}
  end

  @tag scenario: "verification/FR-1091/S1"
  test "text moves inside a pool without a finding", %{tmp_dir: dir} do
    assert @sizes |> Map.values() |> Enum.sum() == 52_827
    lane!(dir, Map.put(docs(), "docs/bytes.ceiling", "CLAUDE.md 600\n#{@pool}\n"))

    GitFixture.put!(dir, "docs/agents/testing-fixtures.md", sized(10_000 - 900))
    GitFixture.put!(dir, "docs/agents/testing-runs.md", sized(8_000 + 900 + 600))

    assert DocRules.main([], dir) == :ok
  end

  @tag scenario: "verification/FR-1091/S2"
  test "a file in two rows fails naming both", %{tmp_dir: dir} do
    ceiling = "CLAUDE.md 600\n#{@pool}\ndocs/agents/testing-runs.md 9000\n"
    lane!(dir, Map.put(docs(), "docs/bytes.ceiling", ceiling))

    error = assert_raise Mix.Error, fn -> DocRules.main([], dir) end

    assert error.message =~
             "docs/agents/testing-runs.md is in 2 rows of docs/bytes.ceiling: " <>
               "`docs/agents/testing*.md` and `docs/agents/testing-runs.md`"
  end

  test "a write lowers a pool by its sum and keeps a pool that matches a doc" do
    sizes = %{"docs/agents/testing-a.md" => 3000, "docs/agents/testing-b.md" => 3000}

    assert DocRules.lower_bytes("docs/agents/testing*.md 9000\ngone/*.md 4\n", sizes, {10, 512}) ==
             "docs/agents/testing*.md 6600\n"
  end
end
