# protects: testing/FR-1039/S2 - a committed doc holds no generated table marker
defmodule Gatehouse.DocRules.GeneratedMarkerTest do
  use ExUnit.Case, async: true

  import Gatehouse.DocsRepo, only: [lane!: 2]

  alias Gatehouse.{DocRules, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "testing/FR-1039/S2"
  test "a staged gate table marker fails, naming the file and the marker", %{tmp_dir: dir} do
    lane!(dir, %{"docs/agents/gates.md" => "# Gates\n\nProse.\n", "docs/bytes.ceiling" => ""})

    GitFixture.put!(
      dir,
      "docs/agents/gates.md",
      "# Gates\n\nProse.\n\n<!-- gates:start -->\n| Step |\n<!-- gates:end -->\n"
    )

    GitFixture.git!(dir, ["add", "docs/agents/gates.md"])

    error = assert_raise Mix.Error, fn -> DocRules.main([], dir) end
    assert error.message =~ "docs/agents/gates.md:5: holds the generated `gates:start` marker"
    assert error.message =~ "mix gatehouse.brief --gates"
  end

  test "a doc that names the command and holds no marker passes", %{tmp_dir: dir} do
    lane!(dir, %{
      "docs/agents/gates.md" => "# Gates\n\n`mix gatehouse.brief --gates` prints the table.\n",
      "docs/bytes.ceiling" => ""
    })

    assert DocRules.main([], dir) == :ok
  end
end
