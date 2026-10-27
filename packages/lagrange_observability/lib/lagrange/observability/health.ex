defmodule Lagrange.Observability.Health do
  @moduledoc """
  The health sweep (`observability/FR-006`): measures stuck
  runs, failed compensations and effect delivery lag, and emits them on
  `[:lagrange, :health, :swept]`. It repairs nothing.
  """
  @moduledoc tier: :internal

  require Ash.Query

  @stuck_after_s 30 * 60
  @compensation_window_s 24 * 3_600

  @type figures :: %{
          stuck_runs: non_neg_integer(),
          failed_compensations: non_neg_integer(),
          effect_delivery_lag_ms: non_neg_integer()
        }

  @doc "The telemetry events the sweep emits."
  @spec events() :: [[atom()]]
  def events, do: [[:lagrange, :health, :swept]]

  @doc "Measures the figures at `now` (default: the current time) and emits them."
  @spec sweep(keyword()) :: figures()
  def sweep(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    figures = %{
      stuck_runs: stuck_runs(now),
      failed_compensations: failed_compensations(now),
      effect_delivery_lag_ms: effect_delivery_lag_ms(now)
    }

    :telemetry.execute([:lagrange, :health, :swept], figures, %{})
    figures
  end

  defp stuck_runs(now) do
    cutoff = DateTime.add(now, -@stuck_after_s, :second)

    Lagrange.Observability.engine(:stuck_runs, [cutoff], 0)
  end

  defp failed_compensations(now) do
    since = DateTime.add(now, -@compensation_window_s, :second)

    Lagrange.Observability.engine(:failed_compensations, [since], 0)
  end

  defp effect_delivery_lag_ms(now) do
    Lagrange.Effects.Run
    |> Ash.Query.filter(state in [:pending, :retrying])
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.Query.select([:inserted_at])
    |> Ash.Query.limit(1)
    |> Ash.read!(authorize?: false)
    |> case do
      [] -> 0
      [run] -> max(DateTime.diff(now, run.inserted_at, :millisecond), 0)
    end
  end
end
