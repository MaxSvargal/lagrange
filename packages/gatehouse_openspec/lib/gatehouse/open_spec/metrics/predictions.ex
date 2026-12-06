defmodule Gatehouse.OpenSpec.Metrics.Predictions do
  @moduledoc """
  The scorecard of directions and bets (`coding-loop/FR-2056`, design D10):
  per author, an operator or `tool:NAME`, the `prediction_scored` events of
  the window, the share whose effect held among those measured, and the
  directions the operator reverted. An `unmeasured` prediction counts in
  the predictions, never in the share.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics

  @doc "`predictions`: per author `predictions`, `held`, `measured`, `share` and `reverted`."
  @spec figures(map()) :: map()
  def figures(ctx) do
    rows =
      ctx.events
      |> Metrics.in_window(ctx.window, "prediction_scored")
      |> Enum.group_by(& &1["data"]["author"], & &1["data"])
      |> Map.new(fn {author, scored} -> {author, row(scored)} end)

    %{predictions: rows}
  end

  @doc "The report's line per author."
  @spec lines(map()) :: [String.t()]
  def lines(%{predictions: rows}) do
    for {author, r} <- Enum.sort(rows) do
      share = if r.share, do: "#{round(r.share * 100)}%", else: "-"

      "  predictions #{author}: #{r.predictions}, held #{share} (#{r.held}/#{r.measured}), " <>
        "reverted #{r.reverted}"
    end
  end

  def lines(_figures), do: []

  defp row(scored) do
    held = Enum.count(scored, &(&1["outcome"] == "held"))
    measured = Enum.count(scored, &(&1["outcome"] in ~w(held missed)))

    %{
      predictions: length(scored),
      held: held,
      measured: measured,
      share: if(measured > 0, do: held / measured),
      reverted: Enum.count(scored, &(&1["reverted"] == true))
    }
  end
end
