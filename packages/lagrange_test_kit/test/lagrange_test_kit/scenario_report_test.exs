defmodule LagrangeTestKit.ScenarioReportTest do
  @moduledoc "`verification/FR-1080`: the report mix gatehouse.openspec.ash_verify splits into one verdict per scenario."
  use ExUnit.Case, async: true

  # protects: the scenario report's row shape, its COMPLETE summary, tab escaping, and that it records nothing unset

  alias LagrangeTestKit.ScenarioReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp report_of(tmp, tests) do
    path = Path.join(tmp, "report.tsv")
    {:ok, pid} = GenServer.start_link(ScenarioReport, loop_report: path)

    for test <- tests, do: GenServer.cast(pid, {:test_finished, test})
    GenServer.cast(pid, {:suite_finished, %{run: 0, async: 0, load: nil}})
    GenServer.stop(pid)

    path |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, "\t"))
  end

  defp finished(name, state, tags),
    do: %ExUnit.Test{module: Shop.ItemTest, name: name, state: state, tags: tags}

  test "one row per test with its state, quarantine, scenario and file, then the summary",
       %{tmp_dir: tmp} do
    rows =
      report_of(tmp, [
        finished(:"test a", nil, %{scenario: "fixture-shop/FR-1/S1", file: "/c/a_test.exs"}),
        finished(:"test b", {:failed, []}, %{scenario: ["fixture-shop/FR-1/S1"], quarantine: true}),
        finished(:"test c", {:excluded, "x"}, %{}),
        finished(:"test d", {:invalid, nil}, %{scenario: nil})
      ])

    assert rows == [
             [
               "test",
               "Shop.ItemTest",
               "test a",
               "passed",
               "-",
               "fixture-shop/FR-1/S1",
               "/c/a_test.exs"
             ],
             [
               "test",
               "Shop.ItemTest",
               "test b",
               "failed",
               "quarantine",
               ~s(["fixture-shop/FR-1/S1"]),
               "-"
             ],
             ["test", "Shop.ItemTest", "test c", "excluded", "-", "-", "-"],
             ["test", "Shop.ItemTest", "test d", "invalid", "-", "-", "-"],
             ["summary", "4", "1", "1", "0", "1", "COMPLETE"]
           ]
  end

  test "a tab or newline in a name keeps the row's field count", %{tmp_dir: tmp} do
    [row, _summary] = report_of(tmp, [finished(:"test a\tb\nc", nil, %{})])
    assert length(row) == 7
    assert Enum.at(row, 2) == "test a\\tb\\nc"
  end

  test "an empty destination records nothing" do
    assert ScenarioReport.init(loop_report: "") == {:ok, :disabled}
  end
end
