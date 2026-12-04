defmodule LagrangeTestKit.ScenarioResultsTest do
  @moduledoc "`testing/FR-1536`: the scenario report keeps each scenario's latest result across runs."
  use ExUnit.Case, async: true

  # guards: LagrangeTestKit.ScenarioReport, scenario ids from the tags in scenario_tags: and the merged scenario_results: file

  alias LagrangeTestKit.ScenarioReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp run(opts, tests) do
    {:ok, pid} = GenServer.start_link(ScenarioReport, opts)
    for test <- tests, do: GenServer.cast(pid, {:test_finished, test})
    GenServer.cast(pid, {:suite_finished, %{run: 0, async: 0, load: nil}})
    GenServer.stop(pid)
  end

  defp finished(name, state, tags),
    do: %ExUnit.Test{module: Shop.ItemTest, name: name, state: state, tags: tags}

  defp results(path) do
    path
    |> File.read!()
    |> Jason.decode!()
    |> Map.new(fn {id, entry} -> {id, entry["result"]} end)
  end

  @tag scenario: "testing/FR-1536/S1"
  test "a partial run keeps the scenarios it did not test", %{tmp_dir: tmp} do
    path = Path.join(tmp, "results.json")
    at = "2026-11-24T00:00:00Z"

    File.write!(
      path,
      Jason.encode!(%{
        "A" => %{"result" => "passed", "at" => at},
        "B" => %{"result" => "failed", "at" => at}
      })
    )

    run([loop_report: "", scenario_tags: [:criterion], scenario_results: path], [
      finished(:"test b and c", nil, %{criterion: ["B", "C"]})
    ])

    assert results(path) == %{"A" => "passed", "B" => "passed", "C" => "passed"}

    assert %{"A" => %{"at" => ^at}, "B" => %{"at" => b_at}} =
             path |> File.read!() |> Jason.decode!()

    refute b_at == at
  end

  @tag scenario: "testing/FR-1536/S2"
  test "the worst result of a run wins", %{tmp_dir: tmp} do
    path = Path.join(tmp, "results.json")

    run([loop_report: "", scenario_results: path], [
      finished(:"test fails", {:failed, []}, %{scenario: "A"}),
      finished(:"test passes", nil, %{scenario: "A"}),
      finished(:"test skipped", {:skipped, "x"}, %{scenario: "B"}),
      finished(:"test invalid", {:invalid, nil}, %{scenario: "B"}),
      finished(:"test excluded", {:excluded, "x"}, %{scenario: "C"})
    ])

    assert results(path) == %{"A" => "failed", "B" => "invalid"}
  end

  @tag scenario: "testing/FR-1536/S3"
  test "two runs that end together both merge", %{tmp_dir: tmp} do
    for round <- 1..20 do
      path = Path.join(tmp, "results-#{round}.json")

      ["A", "B"]
      |> Enum.map(fn id ->
        Task.async(fn ->
          run([loop_report: "", scenario_results: path], [
            finished(:"test #{id}", nil, %{scenario: id})
          ])
        end)
      end)
      |> Task.await_many(30_000)

      assert results(path) == %{"A" => "passed", "B" => "passed"}, "round #{round}"
    end
  end

  test "scenario_tags reads every named tag, and the report row joins several ids",
       %{tmp_dir: tmp} do
    report = Path.join(tmp, "report.tsv")
    path = Path.join(tmp, "results.json")

    run([loop_report: report, scenario_tags: [:scenario, :criterion], scenario_results: path], [
      finished(:"test two", nil, %{scenario: "A", criterion: ["B", "C"]})
    ])

    assert results(path) == %{"A" => "passed", "B" => "passed", "C" => "passed"}
    [row | _] = report |> File.read!() |> String.split("\n", trim: true)
    assert Enum.at(String.split(row, "\t"), 5) == "A,B,C"
  end

  test "the settings come from the tests section of .gatehouse.exs", %{tmp_dir: tmp} do
    File.write!(
      Path.join(tmp, ".gatehouse.exs"),
      ~s([tests: [scenario_tags: [:criterion], scenario_results: "_build/criteria.json"]])
    )

    run([loop_report: "", gatehouse_root: tmp], [
      finished(:"test a", nil, %{criterion: "A", scenario: "ignored"})
    ])

    assert results(Path.join(tmp, "_build/criteria.json")) == %{"A" => "passed"}
  end

  test "with neither a report nor a results file, nothing is recorded" do
    assert ScenarioReport.init(loop_report: "", scenario_results: nil) == {:ok, :disabled}
  end
end
