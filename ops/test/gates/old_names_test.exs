defmodule Ops.Gates.OldNamesTest do
  @moduledoc "`testing/FR-309`: the framework tree names no old product outside its allowlist."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag :tmp_dir

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag scenario: "testing/FR-309/S1"
  test "a new old name fails the gate", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/pkg/lib/pkg.ex", "defmodule Pkg do\n  @knob \"AXONN_NEW_KNOB\"\nend\n")
    put(dir, "packages/pkg/CHANGELOG.md", "- renamed AXONN_OLD_KNOB\n")
    put(dir, "ops/baselines/old_names.tsv", "packages/other/**\taxonn\tunrelated\n")

    assert [%{file: "packages/pkg/lib/pkg.ex", line: 2, message: message}] =
             SourceRules.findings(dir, "old_names")

    assert message =~ "ops/baselines/old_names.tsv"
  end

  @tag scenario: "testing/FR-309/S2"
  test "an allowlisted name passes", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/pkg/lib/pkg.ex", "System.get_env(\"AXONN_DB_HOST\")\nAXONN_OTHER\n")

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "# glob\tregex\treason\npackages/*/lib/**\tAXONN_DB_\tthe generated-app contract\n"
    )

    assert [%{line: 2}] = SourceRules.findings(dir, "old_names")
  end
end
