defmodule Lagrange.Metering.PeriodSums do
  @moduledoc """
  A period's consumption sums for the standing (`metering/FR-038`), behind
  `Lagrange.Metering.standing_totals/4`: the
  rows inserted before a watermark trailing the clock by `recent_ms`, kept
  per node in an ETS table this process owns, plus the rows inserted since,
  read each time. A consumption row is append-only and is committed within
  `recent_ms` of its `inserted_at`, so the kept sums never change.

  `config :lagrange_platform, Lagrange.Metering.PeriodSums, recent_ms: 0`
  recounts the whole period on every read. Without the table (a host that
  does not start `Lagrange.Platform.Supervisor`) every read recounts too.
  """
  @moduledoc tier: :internal
  use GenServer

  alias Lagrange.Metering.Actions.PeriodTotals

  @table __MODULE__
  @recent_ms 600_000

  @doc false
  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(nil) do
    :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    {:ok, nil}
  end

  @doc "`PeriodTotals.sums/4` of `tenant_ref` over `[from, to)`. `opts`: `now`, `recent_ms`."
  @spec of(String.t(), DateTime.t(), DateTime.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def of(tenant_ref, from, to, opts \\ []) do
    recent = Keyword.get_lazy(opts, :recent_ms, &recent_ms/0)

    if recent > 0 do
      now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
      watermark = DateTime.add(now, -recent, :millisecond)
      key = {tenant_ref, from, to}

      with {:ok, {mark, kept}} <- kept(key, lookup(key), watermark, recent),
           {:ok, fresh} <- PeriodTotals.sums(tenant_ref, from, to, inserted: {mark, nil}) do
        {:ok, PeriodTotals.add(kept, fresh)}
      end
    else
      PeriodTotals.sums(tenant_ref, from, to)
    end
  end

  defp kept({tenant_ref, from, to} = key, nil, watermark, _recent) do
    with {:ok, sums} <- PeriodTotals.sums(tenant_ref, from, to, inserted: {nil, watermark}),
         do: keep(key, watermark, sums)
  end

  defp kept({tenant_ref, from, to} = key, {mark, sums}, watermark, recent) do
    if DateTime.diff(watermark, mark, :millisecond) > recent do
      with {:ok, more} <- PeriodTotals.sums(tenant_ref, from, to, inserted: {mark, watermark}),
           do: keep(key, watermark, PeriodTotals.add(sums, more))
    else
      {:ok, {mark, sums}}
    end
  end

  defp lookup(key) do
    case :ets.lookup(@table, key) do
      [{^key, mark, sums}] -> {mark, sums}
      [] -> nil
    end
  rescue
    ArgumentError -> nil
  end

  # One entry per tenant: a renewed period's key replaces the last one's.
  defp keep({tenant_ref, _from, _to} = key, mark, sums) do
    :ets.match_delete(@table, {{tenant_ref, :_, :_}, :_, :_})
    :ets.insert(@table, {key, mark, sums})
    {:ok, {mark, sums}}
  rescue
    ArgumentError -> {:ok, {mark, sums}}
  end

  defp recent_ms,
    do:
      Application.get_env(:lagrange_platform, __MODULE__, [])
      |> Keyword.get(:recent_ms, @recent_ms)
end
