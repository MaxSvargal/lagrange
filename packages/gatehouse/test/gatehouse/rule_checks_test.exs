defmodule Gatehouse.RuleChecksTest do
  @moduledoc """
  `verification/FR-1253`: a rule line of the usage rules, a skill or an
  agent rules file names the check that holds it or why none does; the
  lines that name neither stay under their file's row.
  """
  # protects: verification/FR-1253
  use ExUnit.Case, async: true

  alias Gatehouse.RuleChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rules "packages/kit/usage-rules.md"
  @line "- Never call `Repo` from a LiveView."

  defp project(root, rules, ceiling) do
    write(root, ".gatehouse.exs", "[rule_checks: [ceiling: \"unchecked_rules.ceiling\"]]")
    write(root, @rules, "# Kit\n\nProse never counts.\n\n" <> rules <> "\n")
    write(root, "unchecked_rules.ceiling", ceiling)
    root
  end

  defp write(root, rel, text) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp findings(root), do: RuleChecks.check(root, known: ["format", "boundary"])

  @tag scenario: "verification/FR-1253/S1"
  @tag subject: "verification/FR-1253/S1/a-rule-with-no-check"
  test "a rule line above its file's row fails, naming the file and line", %{tmp_dir: root} do
    project(root, @line, "#{@rules} 0\n")

    assert [%{file: @rules, line: 5, message: message}] = findings(root)
    assert message =~ "1 rule line"
    assert message =~ "row 0"
  end

  @tag subject: "verification/FR-1253/S1/within-the-row"
  test "lines within their row pass, and a file with no row has the row 0", %{tmp_dir: root} do
    project(root, @line, "#{@rules} 1\n")
    assert findings(root) == []

    write(root, "unchecked_rules.ceiling", "# no rows\n")
    assert [%{line: 5}] = findings(root)
  end

  @tag scenario: "verification/FR-1253/S2"
  @tag subject: "verification/FR-1253/S2/a-check-that-does-not-exist"
  test "a check name that resolves to nothing fails, naming the line and the name", %{
    tmp_dir: root
  } do
    project(root, "- Never call `Repo` from a LiveView. (check: no_repo_in_live)", "")

    assert [%{file: @rules, line: 5, message: message}] = findings(root)
    assert message =~ "no_repo_in_live"
  end

  @tag subject: "verification/FR-1253/S2/a-name-that-resolves"
  test "a gate step, a source rule, Boundary and a Spark verifier resolve", %{tmp_dir: root} do
    project(root, "- Always format. (check: format, boundary)", "")
    assert findings(root) == []

    defmodule FixtureVerifier do
      @behaviour Spark.Dsl.Verifier
      def verify(_dsl), do: :ok
    end

    assert RuleChecks.verifier?(inspect(FixtureVerifier))
    refute RuleChecks.verifier?("Gatehouse.RuleChecks")
    refute RuleChecks.verifier?("no_repo_in_live")
  end

  @tag scenario: "verification/FR-1253/S3"
  @tag subject: "verification/FR-1253/S3/advisory"
  test "an advisory line is reported nowhere, and one with no reason counts", %{tmp_dir: root} do
    project(root, @line <> " (advisory: style; no check decides it)", "")
    assert findings(root) == []

    project(root, @line <> " (advisory: )", "")
    assert [%{line: 5}] = findings(root)
  end

  @tag subject: "verification/FR-1253/write-lowers-only"
  test "a write lowers rows, drops gone files and raises nothing", %{tmp_dir: root} do
    project(root, @line, "# the counts\n#{@rules} 3\npackages/gone/usage-rules.md 2\n")
    assert RuleChecks.write(root) == :ok
    assert File.read!(Path.join(root, "unchecked_rules.ceiling")) == "# the counts\n#{@rules} 1\n"

    write(root, @rules, "#{@line}\n- Always ask.\n")
    assert RuleChecks.write(root) == :ok
    assert File.read!(Path.join(root, "unchecked_rules.ceiling")) == "# the counts\n#{@rules} 1\n"
  end

  @tag subject: "verification/FR-1253/first-rows"
  test "the first write of a missing ledger holds today's counts", %{tmp_dir: root} do
    project(root, @line, "")
    File.rm!(Path.join(root, "unchecked_rules.ceiling"))
    assert RuleChecks.write(root) == :ok
    assert File.read!(Path.join(root, "unchecked_rules.ceiling")) =~ "\n#{@rules} 1\n"
  end
end
