defmodule Lagrange.Loop.ForecastTest do
  # protects: a change starts when its dependencies ended and its stream has a slot, and ends from its stream's rate (coding-loop/FR-934)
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

  defp plain, do: [row("a", 8), row("b", 4), row("c", 4)]

  defp window(forecast, id), do: {forecast.changes[id].start, forecast.changes[id].end}

  @tag scenario: "coding-loop/FR-934/S1"
  test "a stream runs no more than its slots" do
    forecast = Forecast.run(plain(), @inputs)

    assert window(forecast, "a") == {0, 4}
    assert window(forecast, "b") == {0, 2}
    assert window(forecast, "c") == {2, 4}
  end

  @tag scenario: "coding-loop/FR-934/S2"
  test "dependencies come first" do
    forecast = Forecast.run([row("d", 2, deps: ["a"]) | plain()], @inputs)

    assert window(forecast, "d") == {4, 5}
    assert forecast.changes["d"].rung == 1
    assert forecast.changes["a"].rung == 0
  end

  @tag scenario: "coding-loop/FR-934/S3"
  test "the late end uses the low rate" do
    forecast = Forecast.run(plain(), @inputs)

    assert forecast.changes["a"].late_end == 8
    assert forecast.streams["gates"].late_end == 8
  end

  @tag scenario: "coding-loop/FR-934/S4"
  test "the critical chain and a milestone" do
    rows = [row("d", 2, deps: ["a"], milestone: "m1") | plain()]
    forecast = Forecast.run(rows, @inputs)

    assert forecast.critical == ["a", "d"]
    assert forecast.changes["a"].critical and forecast.changes["d"].critical
    refute forecast.changes["b"].critical
    assert forecast.milestones["m1"].end == 5
  end
end
