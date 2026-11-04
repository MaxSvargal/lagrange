defmodule Lagrange.Metering.Bounds do
  @moduledoc """
  Metering's stated bounds, in one place. Each is a function with a config
  key behind it.

      deduplication window     7 days      operator-tunable
      API requests per token   600/minute  operator-tunable

  Spend is capped per run by its budget and per unpaid tenant by its
  period's allowance; both are listed by `Lagrange.Metering.spend_bounds/0`
  with the write paths that consult them. The no-output deadline is
  model access's, not restated here. A dedup window
  longer than retention is unenforceable; records are kept with no expiry.
  """
  @moduledoc tier: :public

  @deduplication_window_ms 7 * 24 * 60 * 60 * 1_000

  @doc """
  Every stated bound, as a map, so a dropped bound is detectable.
  """
  @spec all() :: %{atom() => term()}
  def all do
    %{
      deduplication_window_ms: deduplication_window_ms(),
      api_requests_per_minute: api_requests_per_minute()
    }
  end

  @doc """
  The window within which a duplicate consumption report is detected.

  Seven days: covers a provider outage plus a weekend, the realistic worst
  case for a delayed re-report. A re-report outside the window is a
  distinguishable condition, enforced by `Lagrange.Metering.ConsumptionRecord`'s
  `upsert_condition`.
  """
  @spec deduplication_window_ms() :: pos_integer()
  def deduplication_window_ms do
    config(:deduplication_window_ms, @deduplication_window_ms)
  end

  @doc """
  How many v1 API requests one token may make in a minute (`api/FR-008`).
  The request past it is answered 429 with `Retry-After`.
  """
  @spec api_requests_per_minute() :: pos_integer()
  def api_requests_per_minute, do: config(:api_requests_per_minute, 600)

  @doc """
  How long metering records are retained: `:indefinite`.

  Stated explicitly because the deduplication window is only enforceable
  while its rows exist; a finite retention must be checked against it.
  """
  @spec retention_ms() :: :indefinite | pos_integer()
  def retention_ms, do: config(:retention_ms, :indefinite)

  defp config(key, default) do
    :lagrange_kernel
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end
end
