defmodule Lagrange.Loop.ForecastUnplacedTest do
  # protects: a change the forecast cannot place is named with its reason and never placed at now; a held change is still planned (coding-loop/FR-935)
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Forecast

  @rates %{"gates" => %{median: 28, p20: 14, thin: false, concurrency: 2}}
  @inputs %{rates: @rates, repo: %{median: 28, p20: 14}, wip: %{"gates" => 2}}

  defp row(id, open, extra \\ %{}) do
    Map.merge(
      %{id: id, status: "approved", stream: "gates", open: open, total: open, deps: []},
      Map.new(extra)
    )
  end

  @tag scenario: "coding-loop/FR-935/S1"
  test "an unknown dependency is named" do
    rows = [row("e", 3, unknown: ["151"]), row("f", 2, deps: ["e"])]
    changes = Forecast.run(rows, @inputs).changes

    assert changes["e"].reason == "unknown_dependency 151"
    assert changes["e"].start == nil
    assert changes["f"].reason == "after_unplaced"
    assert changes["f"].start == nil
  end

  @tag scenario: "coding-loop/FR-935/S2"
  test "no rate leaves the change unplaced" do
    forecast = Forecast.run([row("g", 5)], %{@inputs | rates: %{}, repo: %{median: 0, p20: 0}})

    assert %{reason: "no_rate", start: nil, end: nil} = forecast.changes["g"]
    assert forecast.unplaced == %{"no_rate" => 1}
  end

  test "a draft, a cycle and an empty change are named" do
    rows = [
      row("d", 1, status: "draft"),
      row("x", 1, deps: ["y"]),
      row("y", 1, deps: ["x"]),
      row("z", 0)
    ]

    changes = Forecast.run(rows, @inputs).changes

    assert changes["d"].reason == "draft"
    assert changes["x"].reason == "cycle"
    assert changes["y"].reason == "cycle"
    assert changes["z"].reason == "no_tasks"
  end

  @tag scenario: "coding-loop/FR-935/S3"
  test "a held change is still planned" do
    rows = [row("a", 8), row("b", 4), row("c", 4)]

    forecast =
      Forecast.run(
        rows,
        Map.merge(@inputs, %{holds: ["change:a"], all_since: "2026-11-25T13:00:00Z"})
      )

    assert forecast.changes["a"].held == "change:a"
    assert {forecast.changes["a"].start, forecast.changes["a"].end} == {0, 4}
    assert forecast.changes["b"].held == nil
    assert forecast.held == "2026-11-25T13:00:00Z"
  end
end
