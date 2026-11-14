# protects: verification/FR-1094/S1 S2 - a hot doc over its row fails the diff that touched it
defmodule Gatehouse.DocRulesHotTest do
  use ExUnit.Case, async: true

  import Gatehouse.DocsRepo, only: [lane!: 3, sized: 1]

  alias Gatehouse.{DocRules, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @rule "Code must be formatted. (check: format)\n\n"
  @hot ~S|, hot: ["CLAUDE.md", "AGENTS.md"]|

  defp claude(size), do: @rule <> sized(size - byte_size(@rule))

  @tag scenario: "verification/FR-1094/S1"
  test "growing the always-loaded doc fails the diff, naming its size and row", %{tmp_dir: dir} do
    lane!(dir, %{"CLAUDE.md" => claude(4238), "docs/bytes.ceiling" => "CLAUDE.md 4750\n"}, @hot)
    GitFixture.put!(dir, "CLAUDE.md", claude(4838))

    error = assert_raise Mix.Error, fn -> DocRules.main([], dir) end
    assert error.message =~ "CLAUDE.md: 4838 bytes, over its row of 4750 in docs/bytes.ceiling"
  end

  @tag scenario: "verification/FR-1094/S2"
  test "a lane that did not touch it passes", %{tmp_dir: dir} do
    lane!(dir, %{"CLAUDE.md" => claude(4838), "docs/bytes.ceiling" => "CLAUDE.md 4750\n"}, @hot)
    GitFixture.put!(dir, "packages/gatehouse/lib/x.ex", "defmodule X, do: nil\n")
    GitFixture.commit!(dir, "lane work")

    assert DocRules.main([], dir) == :ok
  end
end
