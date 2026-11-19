defmodule LagrangeConsole.Delivery do
  @moduledoc """
  The Delivery page's figures (`monitoring-console/FR-011`): the reds by
  cause, first pass, lane setup and tokens by model of
  `Gatehouse.OpenSpec.Metrics` over the range's gate and agent events, in
  all and per day, and the compile step's time from its `gate_step`
  events. A figure with no events is `:not_collected`.
  """
  alias Gatehouse.OpenSpec.Metrics
  alias LagrangeConsole.Waits

  @kinds ~w(gate_run gate_step step_flake lane_setup lane_started agent_usage land loop_repair)
  @causes ~w(defect flaky overload environment drift lost)
  @ran ~w(ok warned failed)

  @doc "The event kinds the figures read."
  @spec kinds() :: [String.t()]
  def kinds, do: @kinds

  @doc "The causes a red is put down to, in the order the page shows them."
  @spec causes() :: [String.t()]
  def causes, do: @causes

  @doc "The figures of `events` between `from` and `to`, in all and per UTC day."
  @spec build([map()], {DateTime.t(), DateTime.t()}) :: map()
  def build(events, {from, to}) do
    rows = Enum.map(events, & &1.envelope)

    days =
      for day <- Date.range(DateTime.to_date(from), DateTime.to_date(to)) do
        start = DateTime.new!(day, ~T[00:00:00])
        window = %{from: max_at(start, from), to: min_at(DateTime.add(start, 86_400), to)}
        rows |> figures(window) |> Map.put(:day, day)
      end

    rows |> figures(%{from: from, to: to}) |> Map.put(:days, days)
  end

  defp figures(rows, window) do
    week = Metrics.week(%{events: rows}, window)

    %{
      reds: week.reds,
      first_pass: week.first_pass,
      lane_setup: lane_setup(week.lane_setup),
      models:
        Map.new(week.models, fn {model, m} -> {model, Map.take(m, [:tokens, :per_task])} end),
      compile: compile(rows, window)
    }
  end

  defp lane_setup(%{count: 0}), do: :not_collected
  defp lane_setup(setup), do: %{p50: setup.median_s, p90: setup.p90_s, count: setup.count}

  defp compile(rows, window) do
    seconds =
      for %{"kind" => "gate_step", "data" => %{"step" => "compile"} = data} = row <- rows,
          data["status"] in @ran,
          is_number(data["seconds"]),
          Metrics.within?(Metrics.at(row), window),
          do: data["seconds"]

    case seconds do
      [] -> :not_collected
      _ -> %{p50: Waits.quantile(seconds, 0.5), p90: Waits.quantile(seconds, 0.9)}
    end
  end

  @doc "The share of `reds` put down to `cause`, or `nil` with no red."
  @spec share(map(), String.t()) :: float() | nil
  def share(%{total: 0}, _cause), do: nil
  def share(reds, "false"), do: reds.false_share
  def share(reds, cause), do: Map.get(reds.causes, cause, 0) / reds.total

  defp max_at(a, b), do: if(DateTime.compare(a, b) == :lt, do: b, else: a)
  defp min_at(a, b), do: if(DateTime.compare(a, b) == :gt, do: b, else: a)
end
