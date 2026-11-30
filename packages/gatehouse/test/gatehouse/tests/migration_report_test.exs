defmodule Gatehouse.Tests.MigrationReportTest do
  @moduledoc """
  `mix gatehouse.migration_report` measures the test files a diff changes on the base tree and on
  the tip tree and fails a migration that is slower, flakier or weaker (`testing/FR-1623`). The
  runs of the files and the mutation runs are stubbed through the `:measure` and `:mutants`
  options; lines and assertion lines come from real git.
  """
  # protects: testing/FR-1623 - a test migration is measured file by file and fails when it is slower, flaky or weaker
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Tests.MigrationReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @file_path "test/shop_test.exs"

  @base """
  defmodule ShopTest do
    use ExUnit.Case

    test "totals" do
      assert Shop.total([1, 2]) == 3
      assert Shop.total([]) == 0
    end
  end
  """

  @tip """
  defmodule ShopTest do
    use ExUnit.Case

    test "totals" do
      Process.sleep(200)
      assert Shop.total([1, 2]) == 3
      assert Shop.total([]) == 0
    end

    test "negatives" do
      assert Shop.total([-1]) == -1
    end
  end
  """

  setup %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => "[]\n", @file_path => @base})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, @file_path, @tip)
    commit!(dir, "migrate")
    :ok
  end

  defp measure(base, tip), do: fn tree, _file -> Map.fetch!(%{base: base, tip: tip}, tree) end
  defp run(dir, opts), do: MigrationReport.run(dir, [base: "main"] ++ opts)

  @same %{ms: [1000, 1000, 1000], failed: 0, tests: 1}

  @tag scenario: "testing/FR-1623/S1"
  test "a file 200 ms slower fails the report with both medians, and the total holds both trees",
       %{tmp_dir: dir} do
    slower = %{@same | ms: [1200, 1200, 1200], tests: 2}

    assert {:error, message, report} =
             run(dir, measure: measure(@same, slower), mutants: fn _tree, _file -> nil end)

    assert message =~ @file_path
    assert message =~ "slower"
    assert message =~ "1000"
    assert message =~ "1200"

    assert report.total.base.lines == 8
    assert report.total.tip.lines == 13
    assert report.total.base.tests == 1
    assert report.total.tip.tests == 2
    assert report.total.base.assertions == 2
    assert report.total.tip.assertions == 3
    assert File.read!(Path.join(dir, "migration.report")) =~ @file_path
  end

  @tag scenario: "testing/FR-1623/S2"
  test "a tip whose moved test fails in one of three runs fails naming it", %{tmp_dir: dir} do
    flaky = %{@same | failed: 1}

    assert {:error, message, _report} =
             run(dir, measure: measure(@same, flaky), mutants: fn _tree, _file -> nil end)

    assert message =~ @file_path
    assert message =~ "failed 1 of 3 runs"
  end

  @tag scenario: "testing/FR-1623/S2"
  test "a tip that lets one more mutant survive fails naming it", %{tmp_dir: dir} do
    mutants = fn
      :base, _file -> 2
      :tip, _file -> 3
    end

    assert {:error, message, _report} =
             run(dir, measure: measure(@same, @same), mutants: mutants)

    assert message =~ @file_path
    assert message =~ "1 more surviving mutant"
  end

  test "a tip no worse is green and written as green", %{tmp_dir: dir} do
    assert {:ok, report} =
             run(dir, measure: measure(@same, @same), mutants: fn _tree, _file -> 2 end)

    assert report.green?
    assert File.read!(Path.join(dir, "migration.report")) =~ "result: green"
  end
end
