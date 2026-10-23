defmodule Axonn.Metering do
  @moduledoc """
  The authoritative account of what was consumed, what it cost, and on whose
  behalf.

  Stated bounds live in `Axonn.Metering.Bounds`. Spend is bounded twice
  (`spend_bounds/0`): each run by its budget, and an unpaid tenant by its
  period's allowance, the hard limit.

  Every resource here lives in the platform database's public schema, because
  consumption records must survive offboarding, which is a scrub
  (`Axonn.Metering.Changes.DeidentifyTenantRecords`), not a delete. Isolation
  is by policy, not placement, so the policies are load-bearing.

  `tenant_ref`, `project_ref` and `run_ref` are opaque strings, not
  relationships, so a record stays readable after its targets are gone.

  `DeidentifyTenantRecords.surrogate_for/1` is a keyed HMAC. Telemetry
  de-identification must call it rather than reimplement it, or its output
  will not join with the ledger.

  Meters are the product's declaration (`meters/0`).
  """
  use Ash.Domain

  resources do
    resource Axonn.Metering.ConsumptionRecord do
      define(:record_consumption, action: :record)
      define(:list_consumption, action: :read)
      define(:period_totals, action: :period_totals, args: [:tenant_ref, :from, :to])
    end

    resource Axonn.Metering.AccountingGap do
      define(:record_accounting_gap, action: :record)
      define(:list_accounting_gaps, action: :read)
    end

    resource(Axonn.Metering.OffboardedTenant)

    resource Axonn.Metering.SpendAuthorization do
      define(:record_spend_authorization, action: :record)
      define(:list_spend_authorizations, action: :read)
    end
  end

  @doc "The meters the release's product declares, in declaration order (`platform/FR-035`)."
  @spec meters() :: [Axonn.Product.Meter.t()]
  def meters, do: Axonn.Product.Declaration.meters()

  @doc """
  What a period's `period_totals/4` amount to in credits of `per_credit`
  tokens (`metering/FR-002`): agents by their tokens, images by their price,
  rounded up, with the number of images. The one place a figure becomes
  credits, so the usage and billing sections cannot disagree.
  """
  @spec credits(map(), pos_integer()) :: %{
          agents: non_neg_integer(),
          images: non_neg_integer(),
          image_count: non_neg_integer(),
          used: non_neg_integer()
        }
  def credits(totals, per_credit) do
    agents = div(totals.platform_supplied - totals.image_tokens, per_credit)
    images = totals.image_credits |> Decimal.round(0, :up) |> Decimal.to_integer()

    %{agents: agents, images: images, image_count: totals.images, used: agents + images}
  end

  @doc """
  `period_totals/4` of `tenant_ref` over `[from, to)` for the standing,
  counting only the recent rows on each read (`metering/FR-038`,
  `Axonn.Metering.PeriodSums`). `opts`: `now`, `recent_ms`.
  """
  @spec standing_totals(String.t(), DateTime.t(), DateTime.t(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def standing_totals(tenant_ref, from, to, opts \\ []) do
    with {:ok, sums} <- Axonn.Metering.PeriodSums.of(tenant_ref, from, to, opts),
         do: {:ok, Axonn.Metering.Actions.PeriodTotals.totals(sums)}
  end

  @doc "The process that keeps `standing_totals/4`'s sums, for the platform supervisor."
  def child_spec(opts), do: Axonn.Metering.PeriodSums.child_spec(opts)

  @doc """
  Platform-funded tokens per tenant, each over its own half-open period, in
  one query: agents' token rows plus platform tools' credits in tokens, as
  `Axonn.Metering.Actions.PeriodTotals` counts them. `periods` maps a
  `tenant_ref` to `{from, to}`; a tenant with nothing recorded sums to 0.
  For a page of tenants; `period_totals/4` is the one-tenant form.
  """
  @spec platform_tokens_by_tenant(%{String.t() => {DateTime.t(), DateTime.t()}}) ::
          %{String.t() => non_neg_integer()}
  def platform_tokens_by_tenant(periods) when map_size(periods) == 0, do: %{}

  def platform_tokens_by_tenant(periods) do
    require Ash.Expr
    require Ash.Query

    token_units = Axonn.Metering.ConsumptionRecord.token_units()
    refs = Enum.with_index(periods)

    # Aggregate names are atoms; `t0`..`tN` and `c0`..`cN` are bounded by the
    # page size, and the same names are reused by every page.
    aggregates =
      for {{ref, {from, to}}, index} <- refs,
          aggregate <- [
            {:"t#{index}", :sum,
             field: :quantity,
             default: 0,
             query: [
               filter:
                 Ash.Expr.expr(
                   tenant_ref == ^ref and occurred_at >= ^from and occurred_at < ^to and
                     unit in ^token_units and backend_kind != :platform_tool
                 )
             ]},
            {:"c#{index}", :sum,
             field: :credits,
             default: 0,
             query: [
               filter:
                 Ash.Expr.expr(
                   tenant_ref == ^ref and occurred_at >= ^from and occurred_at < ^to and
                     unit == :requests and backend_kind == :platform_tool
                 )
             ]}
          ],
          do: aggregate

    {:ok, sums} =
      Axonn.Metering.ConsumptionRecord
      |> Ash.Query.filter(
        tenant_ref in ^Map.keys(periods) and funding_source == :platform_supplied
      )
      |> Ash.aggregate(aggregates, authorize?: false)

    Map.new(refs, fn {{ref, _period}, index} ->
      credits = Decimal.new(sums[:"c#{index}"] || 0)

      {ref,
       to_tokens(sums[:"t#{index}"]) + Axonn.Metering.Actions.PeriodTotals.credit_tokens(credits)}
    end)
  end

  @doc """
  Platform-funded tokens one application of `tenant_ref` spent over the
  half-open `[from, to)`: the figure its monthly cap is held against
  (`metering/FR-028`).
  """
  @spec project_tokens(String.t(), String.t(), DateTime.t(), DateTime.t()) :: non_neg_integer()
  def project_tokens(tenant_ref, project_ref, from, to) do
    require Ash.Query

    token_units = Axonn.Metering.ConsumptionRecord.token_units()

    {:ok, sum} =
      Axonn.Metering.ConsumptionRecord
      |> Ash.Query.filter(
        tenant_ref == ^tenant_ref and project_ref == ^project_ref and unit in ^token_units and
          funding_source == :platform_supplied and occurred_at >= ^from and occurred_at < ^to
      )
      |> Ash.sum(:quantity, authorize?: false)

    to_tokens(sum)
  end

  defp to_tokens(nil), do: 0
  defp to_tokens(%Decimal{} = sum), do: sum |> Decimal.round(0, :down) |> Decimal.to_integer()
  defp to_tokens(sum) when is_integer(sum), do: sum

  @doc """
  Whether a returned record was a re-report arriving **outside** the stated
  deduplication window, which callers must be able to tell apart from new
  consumption.

  Reads `:upsert_skipped`. On PostgreSQL 17 the three outcomes are:

      first report            -> upsert_action: :insert, upsert_skipped: nil
      duplicate in window     -> upsert_action: :update, upsert_skipped: nil
      re-report out of window -> upsert_action: nil,     upsert_skipped: true

  A late re-report is still collapsed by the unique index; this flag makes
  the collapse visible.
  """
  @spec late_rereport?(Ash.Resource.Record.t()) :: boolean()
  def late_rereport?(%{__metadata__: metadata}) do
    Map.get(metadata, :upsert_skipped, false) == true
  end

  require Logger

  alias Axonn.Metering.Workers.MeteringWriter

  @doc "Enqueues one consumption unit; a refused insert becomes a gap."
  @spec enqueue_unit(map()) :: :ok
  # A refused insert becomes an `AccountingGap` through
  # `MeteringWriter.gap/2`, so the loss stays detectable.
  def enqueue_unit(attrs) do
    case attrs |> MeteringWriter.new_unit() |> Oban.insert() do
      {:ok, _job} -> :ok
      {:error, error} -> discard_unit(attrs, error)
    end
  rescue
    # Rescued per unit, so one bad unit cannot take down the other rows.
    error -> discard_unit(attrs, error)
  end

  defp discard_unit(attrs, error) do
    Logger.error("""
    [015 FR-021b] a consumption unit could not be enqueued; recording an
    accounting gap rather than losing it.
    unit: #{attrs[:source]} / #{attrs[:source_event_id]} tenant: #{inspect(attrs[:tenant_ref])}
    error: #{inspect(error)}
    """)

    _ = MeteringWriter.gap(attrs, error)
    :ok
  end

  @doc "Records an accounting gap inline; a refused write is logged."
  @spec record_gap(map()) :: :ok
  # Written inline: a gap is rare and the only record the invocation
  # happened. A refused write logs everything the gap would have held.
  def record_gap(attrs) do
    case Axonn.Metering.record_accounting_gap(attrs, authorize?: false) do
      {:ok, _gap} ->
        :ok

      {:error, error} ->
        Logger.error("""
        [015 FR-029e] accounting gap could not be recorded -- the invocation is recorded nowhere.
        gap: #{inspect(attrs)}
        error: #{inspect(error)}
        """)

        :ok
    end
  end

  @doc """
  The spend bounds metering states (`metering/FR-005`), each with the write
  paths that consult it, as the framework registers them in
  `:spend_bound_consulters`. A bound no write path consults is dormant and
  is not listed.
  """
  @spec spend_bounds() :: %{atom() => %{consulted_by: [module()]}}
  def spend_bounds do
    consulters = Axonn.Config.get_env(:axonn, :spend_bound_consulters, %{})

    for bound <- [:run_budget, :hard_limit],
        callers = Map.get(consulters, bound, []),
        callers != [],
        into: %{},
        do: {bound, %{consulted_by: callers}}
  end

  @doc "What `run` has spent: `Axonn.Metering.Actions.RunSpend`."
  @spec run_spend(%{id: Ash.UUID.t(), spent_usd: Decimal.t()}) ::
          {:ok, Decimal.t()} | {:error, term()}
  def run_spend(run), do: Axonn.Metering.Actions.RunSpend.run(run)

  @spec run_spend!(%{id: Ash.UUID.t(), spent_usd: Decimal.t()}) :: Decimal.t()
  def run_spend!(run) do
    case run_spend(run) do
      {:ok, spend} -> spend
      {:error, reason} -> raise ArgumentError, "run spend unreadable: #{inspect(reason)}"
    end
  end

  @doc "The reference a tenant's records carry after offboarding."
  @spec deidentified_ref(Ash.UUID.t()) :: String.t()
  def deidentified_ref(tenant_id),
    do: Axonn.Metering.Changes.DeidentifyTenantRecords.surrogate_for(to_string(tenant_id))

  @doc """
  The spend authorisations matching `filter` (`tenant_ref`, optionally
  `run_ref`), oldest first; platform read.
  """
  @spec spend_authorizations!(keyword()) :: [Axonn.Metering.SpendAuthorization.t()]
  def spend_authorizations!(filter) do
    filter = Keyword.take(filter, [:tenant_ref, :run_ref])

    list_spend_authorizations!(
      authorize?: false,
      query: [filter: filter, sort: [occurred_at: :asc]]
    )
  end
end
