# Promoted from openspec/changes/give-tests-their-context-by-declaration/contract/source_scan_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Axonn.Promoted.GiveTestsTheirContextByDeclaration.SourceScanTest do
  @moduledoc "`testing/FR-026` -- a product test that reads source is refused, naming its file and line."
  use ExUnit.Case, async: true
  @moduletag :tmp_dir

  @fixtures Path.join(__DIR__, "fixtures/source_scan")

  setup %{tmp_dir: root} do
    put(root, "apps/a/test.ceiling", "hand_written 9\nunkeyed 9\nslow 0\nsync 0\n")
    %{root: root, app: Path.join(root, "apps/a")}
  end

  defp put(root, path, body) do
    file = Path.join(root, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
  end

  defp findings(app) do
    case Ops.ProductTests.check(app) do
      {:over, findings} -> findings
      {:ok, []} -> []
    end
  end

  defp refused?(findings, file, line),
    do: Enum.any?(findings, &(&1.file == file and &1.line == line))

  @tag scenario: "testing/FR-026/S1"
  @tag subject: "testing/FR-026/S1/a-source-read-is-refused-at-its"
  test "a source read is refused at its line, under lib/, dev/, another package's lib/ and through a bound path; a workspace read is not",
       %{root: root, app: app} do
    for name <- ~w(rule dev_rule inline_rule bound_rule workspace package_rule),
        do:
          put(
            root,
            "apps/a/test/#{name}_test.exs",
            File.read!(Path.join(@fixtures, "#{name}_test.snippet"))
          )

    findings = findings(app)

    assert refused?(findings, "test/rule_test.exs", 5)
    assert refused?(findings, "test/dev_rule_test.exs", 5)
    assert refused?(findings, "test/inline_rule_test.exs", 5)
    assert refused?(findings, "test/bound_rule_test.exs", 5)
    assert refused?(findings, "test/package_rule_test.exs", 7)
    refute refused?(findings, "test/workspace_test.exs", 5)
  end
end
