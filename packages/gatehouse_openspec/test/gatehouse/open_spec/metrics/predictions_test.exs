defmodule Gatehouse.OpenSpec.Metrics.PredictionsTest do
  # protects: coding-loop/FR-2048 the weekly report scores each author's predictions and counts the reverted directions
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.OpenSpec.Metrics.Predictions

  @week %{from: ~U[2026-11-02 00:00:00Z], to: ~U[2026-11-09 00:00:00Z]}

  defp scored(author, outcome, reverted \\ false) do
    %{
      "v" => 1,
      "id" => "e#{System.unique_integer([:positive])}",
      "at" => "2026-11-04T10:00:00Z",
      "lane" => "main",
      "actor" => "orchestrator",
      "kind" => "prediction_scored",
      "data" => %{
        "author" => author,
        "direction" => "direction:#{System.unique_integer([:positive])}",
        "outcome" => outcome,
        "reverted" => reverted
      }
    }
  end

  @tag scenario: "coding-loop/FR-2048/S1"
  test "coding-loop/FR-2048/S1 a week of predictions" do
    events =
      List.duplicate(scored("tool:strategist", "held"), 5) ++
        [scored("tool:strategist", "held", true)] ++
        List.duplicate(scored("tool:strategist", "missed"), 4) ++
        [scored("tool:strategist", "unmeasured"), scored("ann", "missed")]

    report = Metrics.week(%{events: events}, @week)
    row = report.predictions["tool:strategist"]

    assert row.share == 0.6
    assert row.reverted == 1
    assert row.predictions == 11
    assert report.predictions["ann"].share == 0.0

    assert "  predictions tool:strategist: 11, held 60% (6/10), reverted 1" in Predictions.lines(
             report
           )
  end
end
