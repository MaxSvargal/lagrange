defmodule Axonn.Promoted.RunTheSerialTestsAsync.SerialReasonTest do
  @moduledoc """
  Promoted out of the archived change run-the-serial-tests-async.

  `testing/FR-081/S1`–`S3`: a serial module's reason begins with a declared
  resource or an intrinsic reason, and the serial count is held by a ceiling
  that reports.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.SuiteChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, path, body) do
    file = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
  end

  defp serial(dir, name, reason) do
    put(dir, "test/#{name}_test.exs", """
    defmodule P.#{Macro.camelize(name)}Test do
      # Sync: #{reason}
      use ExUnit.Case, async: false

      test "it holds", do: :ok
    end
    """)
  end

  @tag scenario: "testing/FR-081/S1"
  test "a free-text reason is refused at its line, listing the accepted reasons", %{tmp_dir: dir} do
    put(dir, "test/shares.exs", "[app_env: :serial]\n")
    serial(dir, "free", "fails when run async")

    assert [%{file: "test/free_test.exs", line: 3, detail: detail}] =
             Ops.PackageTests.findings(dir, :sync)

    for name <- ~w(compiles_modules node_cwd production_host app_env), do: assert(detail =~ name)
  end

  @tag scenario: "testing/FR-081/S2"
  test "an intrinsic reason passes", %{tmp_dir: dir} do
    serial(dir, "fixtures", "compiles_modules -- defines fixture modules at runtime")

    assert Ops.PackageTests.findings(dir, :sync) == []
  end

  @tag scenario: "testing/FR-081/S3"
  test "a serial module over the ceiling is a reported finding, not a failure", %{tmp_dir: dir} do
    serial(dir, "one", "node_cwd -- cds into a fixture")
    put(dir, "test.ceiling", "lines 999\nsync 1\n")
    assert SuiteChecks.over(dir, SuiteChecks.counts(dir)) == []

    serial(dir, "two", "node_cwd -- cds into another fixture")

    assert [%{report: true, detail: detail}] = SuiteChecks.over(dir, SuiteChecks.counts(dir))
    assert detail =~ "sync 2 > 1"

    assert {[], [_]} =
             SuiteChecks.split(
               SuiteChecks.findings(dir, :sync) ++ SuiteChecks.over(dir, SuiteChecks.counts(dir))
             )
  end
end
