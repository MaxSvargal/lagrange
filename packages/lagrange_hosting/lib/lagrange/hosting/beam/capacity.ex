defmodule Lagrange.Hosting.Beam.Capacity do
  @moduledoc """
  The capacity view's measures and the due mark (`deployment/FR-035`): per
  gateway, the 14-day 95th percentile of its sandbox slice's memory against
  the slice's cap; the runs started per day; the days of the last 7 on which
  a start waited for capacity. A host is due when a percentile reaches 80% of
  its cap or starts waited on 3 or more days; and the sandboxes whose start
  is waiting for capacity now. Advice only: nothing here changes a placement
  or a limit.
  """

  require Ash.Query

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.GatewaySample
  alias Lagrange.Hosting.Beam.Placements

  @window_days 14
  @wait_days 7
  @percentile 0.95
  @memory_due 0.8
  @waits_due 3

  @type gateway_measure :: %{
          gateway: Gateway.t(),
          p95_bytes: non_neg_integer() | nil,
          cap_bytes: non_neg_integer() | nil,
          ratio: float() | nil
        }

  @type due :: {:memory, Gateway.t(), non_neg_integer()} | {:waits, non_neg_integer()}

  @type view :: %{
          gateways: [gateway_measure()],
          runs_per_day: float(),
          wait_days: non_neg_integer(),
          due: [due()],
          waiting: [struct()]
        }

  @doc "Every measure the capacity view shows, as of `now`."
  @spec view(DateTime.t()) :: view()
  def view(now \\ DateTime.utc_now()) do
    since = DateTime.add(now, -@window_days, :day)
    gateways = Enum.map(gateways(), &measure(&1, since))
    wait_days = wait_days(now)

    %{
      gateways: gateways,
      runs_per_day: runs_per_day(since),
      wait_days: wait_days,
      due: memory_due(gateways) ++ waits_due(wait_days),
      waiting: waiting()
    }
  end

  @doc "The percentage of its cap a measured gateway's percentile reached, rounded down."
  @spec percent(gateway_measure()) :: non_neg_integer() | nil
  def percent(%{ratio: nil}), do: nil
  def percent(%{ratio: ratio}), do: trunc(ratio * 100)

  defp gateways do
    Gateway
    |> Ash.Query.sort(node_name: :asc)
    |> Ash.read!(authorize?: false)
  end

  defp measure(gateway, since) do
    samples =
      Ash.Query.for_read(GatewaySample, :since, %{gateway_id: gateway.id, since: since},
        authorize?: false
      )

    p95 = percentile(samples)
    cap = latest_cap(samples)

    %{gateway: gateway, p95_bytes: p95, cap_bytes: cap, ratio: ratio(p95, cap)}
  end

  # `percentile_disc`: the smallest reading whose cumulative share reaches the
  # percentile, read by offset from the database's own sort.
  defp percentile(samples) do
    case Ash.count!(samples, authorize?: false) do
      0 ->
        nil

      count ->
        offset = ceil(@percentile * count) - 1

        samples
        |> Ash.Query.sort(current_bytes: :asc)
        |> Ash.Query.offset(offset)
        |> Ash.Query.limit(1)
        |> Ash.Query.select([:current_bytes])
        |> Ash.read_one!(authorize?: false)
        |> Map.fetch!(:current_bytes)
    end
  end

  defp latest_cap(samples) do
    samples
    |> Ash.Query.sort(sampled_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.select([:cap_bytes])
    |> Ash.read_one!(authorize?: false)
    |> case do
      nil -> nil
      sample -> sample.cap_bytes
    end
  end

  defp ratio(nil, _cap), do: nil
  defp ratio(_p95, cap) when cap in [nil, 0], do: nil
  defp ratio(p95, cap), do: p95 / cap

  defp runs_per_day(since) do
    count =
      Lagrange.Engine.Run
      |> Ash.Query.filter(inserted_at >= ^since)
      |> Ash.count!(authorize?: false)

    count / @window_days
  end

  # One `exists` per day of the window, so the database does the grouping.
  defp wait_days(now) do
    today = DateTime.to_date(now)

    Enum.count(0..(@wait_days - 1), fn back ->
      day = Date.add(today, -back)
      Placements.waited_on?(day)
    end)
  end

  defp waiting do
    case Placements.waiting_ids() do
      [] ->
        []

      ids ->
        Lagrange.Hosting.SandboxRecord
        |> Ash.Query.filter(id in ^ids)
        |> Ash.Query.sort(state_changed_at: :asc)
        |> Ash.Query.select([:id, :environment_ref, :memory_limit_mb, :state_changed_at])
        |> Ash.read!(authorize?: false)
    end
  end

  defp memory_due(gateways) do
    for %{ratio: ratio, gateway: gateway} = measure <- gateways,
        is_float(ratio) and ratio >= @memory_due,
        do: {:memory, gateway, percent(measure)}
  end

  defp waits_due(days) when days >= @waits_due, do: [{:waits, days}]
  defp waits_due(_days), do: []
end
