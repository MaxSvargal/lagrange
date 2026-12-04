defmodule LagrangeConsole.Delivery do
  @moduledoc """
  The Delivery page's figures (`monitoring-console/FR-011`): the reds by
  cause, first pass, lane setup, tokens by model and the landed tasks
  (`verification/FR-1354`) of `Gatehouse.OpenSpec.Metrics` over the
  range's gate, agent and `task_landed` events, in all and per day, and
  the compile step's time from its `gate_step` events and `gate_steps`
  summary entries (`monitoring-console/FR-012`). A figure with no
  events is `:not_collected`.
  """
  alias Gatehouse.OpenSpec.Metrics
  alias LagrangeConsole.Waits

  @kinds ~w(gate_run gate_step gate_steps step_flake lane_setup lane_started agent_usage land loop_repair task_landed)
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
      Date.range(DateTime.to_date(from), DateTime.to_date(to))
      |> Task.async_stream(
        fn day ->
          start = DateTime.new!(day, ~T[00:00:00])
          window = %{from: max_at(start, from), to: min_at(DateTime.add(start, 86_400), to)}
          rows |> figures(Metrics.week(%{events: rows}, window), window) |> Map.put(:day, day)
        end,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, day} -> day end)

    week = Metrics.week(%{events: rows}, %{from: from, to: to})
    landed? = Enum.any?(rows, &(&1["kind"] == "task_landed"))

    rows
    |> figures(week, %{from: from, to: to})
    |> Map.merge(landed(landed?, week, DateTime.diff(to, from) / 86_400))
    |> Map.put(:days, days)
  end

  defp landed(false, _week, _days),
    do: %{lead: :not_collected, per_day: :not_collected, changes: :not_collected}

  defp landed(true, week, days) do
    tasks = week.cost.tasks |> Map.keys() |> Enum.frequencies_by(&hd(String.split(&1, "/")))

    changes =
      for {change, figures} <- week.changes, n = Map.get(tasks, change, 0), n > 0 do
        %{
          change: change,
          landed: n,
          lead_min: figures.lead_min,
          first_pass: figures.first_pass,
          returned: figures.rework.returned
        }
      end

    leads = for %{lead_min: m} <- changes, is_number(m), do: m

    %{
      lead: lead(leads),
      per_day: week.cost.landed / max(days, 1),
      changes: Enum.sort_by(changes, &{-&1.landed, &1.change})
    }
  end

  defp lead([]), do: :not_collected
  defp lead(minutes), do: %{p50: Waits.quantile(minutes, 0.5), p90: Waits.quantile(minutes, 0.9)}

  defp figures(rows, week, window) do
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
      for row <- rows,
          Metrics.within?(Metrics.at(row), window),
          %{"step" => "compile", "seconds" => s} = data <- steps(row),
          data["status"] in @ran,
          is_number(s),
          n = count(data),
          _ <- 1..n//1,
          do: s / n

    case seconds do
      [] -> :not_collected
      _ -> %{p50: Waits.quantile(seconds, 0.5), p90: Waits.quantile(seconds, 0.9)}
    end
  end

  defp steps(%{"kind" => "gate_step", "data" => %{} = data}), do: [data]

  defp steps(%{"kind" => "gate_steps", "data" => %{"steps" => entries}}) when is_list(entries),
    do: Enum.filter(entries, &is_map/1)

  defp steps(_row), do: []

  defp count(%{"count" => n}) when is_integer(n) and n > 0, do: n
  defp count(_data), do: 1

  @doc "The share of `reds` put down to `cause`, or `nil` with no red."
  @spec share(map(), String.t()) :: float() | nil
  def share(%{total: 0}, _cause), do: nil
  def share(reds, "false"), do: reds.false_share
  def share(reds, cause), do: Map.get(reds.causes, cause, 0) / reds.total

  defp max_at(a, b), do: if(DateTime.compare(a, b) == :lt, do: b, else: a)
  defp min_at(a, b), do: if(DateTime.compare(a, b) == :gt, do: b, else: a)
end
