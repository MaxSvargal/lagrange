defmodule Lagrange.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageNamesNoRepoPathTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-056/S2` -- no package source names a path of this repository.
  The `package_names_no_repo_path` row of `ops/declared_rules.exs` checks the
  tree on every gate (`testing/FR-1625`); this test proves the row over
  fixture files.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.Declared

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rows Path.join(Path.expand("../../../..", __DIR__), "ops/declared_rules.exs")
  @rel "packages/p/lib/p.ex"

  defp found(dir, body) do
    path = Path.join(dir, @rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    for f <- Declared.findings(dir, @rows, :package_names_no_repo_path), do: {f.file, f.line}
  end

  @tag scenario: "platform/FR-056/S2"
  test "package source names no apps path", %{tmp_dir: dir} do
    assert found(dir, "a\nFile.read!(\"apps/shop/mix.exs\")\n") == [{@rel, 2}]
    assert found(dir, "File.read!(\"/srv/apps/x\")\n") == []

    # A string is judged on its line, as the test this row replaced read it:
    # text between quotes on two lines names no path.
    assert found(dir, "@doc \"\"\"\nthe deps under\napps/shop are read\n\"\"\"\n") == []
  end
end
