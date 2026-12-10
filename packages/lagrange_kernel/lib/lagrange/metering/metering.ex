defmodule Lagrange.Metering do
  @moduledoc """
  The authoritative account of what was consumed, what it cost, and on whose
  behalf.

  Stated bounds live in `Lagrange.Metering.Bounds`. Spend is bounded twice
  (`spend_bounds/0`): each run by its budget, and an unpaid tenant by its
  period's allowance, the hard limit.

  Every resource here lives in the platform database's public schema, because
  consumption records must survive offboarding, which is a scrub
  (`Lagrange.Metering.Changes.DeidentifyTenantRecords`), not a delete. Isolation
  is by policy, not placement, so the policies are load-bearing.

  `tenant_ref`, `project_ref` and `run_ref` are opaque strings, not
  relationships, so a record stays readable after its targets are gone.

  `DeidentifyTenantRecords.surrogate_for/1` is a keyed HMAC. Telemetry
  de-identification must call it rather than reimplement it, or its output
  will not join with the ledger.

  Meters are the product's declaration (`meters/0`).
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    boundary: [check: [in: false, out: false]]

  resources do
    resource Lagrange.Metering.ConsumptionRecord do
      define(:record_consumption, action: :record)
      define(:list_consumption, action: :read)
      define(:period_totals, action: :period_totals, args: [:tenant_ref, :from, :to])
    end

    resource Lagrange.Metering.AccountingGap do
      define(:record_accounting_gap, action: :record)
      define(:list_accounting_gaps, action: :read)
    end

    resource(Lagrange.Metering.OffboardedTenant)

    resource Lagrange.Metering.SpendAuthorization do
      define(:record_spend_authorization, action: :record)
      define(:list_spend_authorizations, action: :read)
    end
  end

  @doc "The meters the release's product declares, in declaration order (`platform/FR-035`)."
  @spec meters() :: [Lagrange.Product.Meter.t()]
  def meters, do: Lagrange.Product.Declaration.meters()

  @doc """
  What a period's `period_totals/4` amount to in credits of `per_credit`
  tokens (`metering/FR-002`): agents by their tokens, images by their price,
  rounded up, with the number of images. The one place a figure becomes
  credits, so the usage and billing sections cannot disagree. `exact` is the
  unrounded sum, cache reads weighted (`metering/FR-043`).
  """
  @spec credits(map(), pos_integer()) :: %{
          agents: non_neg_integer(),
          images: non_neg_integer(),
          image_count: non_neg_integer(),
          used: non_neg_integer(),
          exact: Decimal.t()
        }
  def credits(totals, per_credit) do
    agents = div(totals.platform_supplied - totals.image_tokens, per_credit)
    images = totals.image_credits |> Decimal.round(0, :up) |> Decimal.to_integer()

    agent_tokens =
      Map.get_lazy(totals, :agent_tokens, fn ->
        Decimal.new(totals.platform_supplied - totals.image_tokens)
      end)

    exact = agent_tokens |> Decimal.div(per_credit) |> Decimal.add(totals.image_credits)

    %{
      agents: agents,
      images: images,
      image_count: totals.images,
      used: agents + images,
      exact: exact
    }
  end

  defp cache_read_weight do
    case Lagrange.Config.product_fact([:billing], :cache_read_weight) do
      nil -> Decimal.new(1)
      weight when is_float(weight) -> Decimal.from_float(weight)
      weight -> Decimal.new(weight)
    end
  end

  @doc """
  Platform-funded agent `tokens`, `cache_read` of them cache reads, as the
  exact tokens credit usage counts, the cache reads at `weight`.
  """
  @spec weighted_tokens(Decimal.t() | number() | nil, Decimal.t() | number() | nil, Decimal.t()) ::
          Decimal.t()
  def weighted_tokens(tokens, cache_read, weight \\ cache_read_weight()) do
    discount = Decimal.mult(decimal(cache_read), Decimal.sub(1, weight))
    Decimal.sub(decimal(tokens), discount)
  end

  defp decimal(nil), do: Decimal.new(0)
  defp decimal(%Decimal{} = sum), do: sum
  defp decimal(sum), do: Decimal.new(sum)

  @doc "The run `run_ref`'s tokens and cost per model, by model, in one grouped query."
  @spec run_totals_by_model(String.t()) :: [
          %{model: String.t() | nil, tokens: Decimal.t() | nil, cost: Decimal.t() | nil}
        ]
  def run_totals_by_model(run_ref) do
    import Ecto.Query

    token_units = Enum.map(Lagrange.Metering.ConsumptionRecord.token_units(), &to_string/1)

    from(r in "consumption_records",
      where: r.run_ref == ^run_ref,
      group_by: r.model_ref,
      order_by: r.model_ref,
      select: %{
        model: r.model_ref,
        tokens: filter(sum(r.quantity), r.unit in ^token_units),
        cost: sum(r.amount)
      }
    )
    |> Lagrange.Resource.repo().all()
  end

  @doc """
  `period_totals/4` of `tenant_ref` over `[from, to)` for the standing,
  counting only the recent rows on each read (`metering/FR-038`,
  `Lagrange.Metering.PeriodSums`). `opts`: `now`, `recent_ms`.
  """
  @spec standing_totals(String.t(), DateTime.t(), DateTime.t(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def standing_totals(tenant_ref, from, to, opts \\ []) do
    with {:ok, sums} <- Lagrange.Metering.PeriodSums.of(tenant_ref, from, to, opts),
         do: {:ok, Lagrange.Metering.Actions.PeriodTotals.totals(sums)}
  end

  @doc "The calendar month now falls in, half-open."
  @spec calendar_month() :: {DateTime.t(), DateTime.t()}
  def calendar_month do
    now = DateTime.utc_now()
    start = %{now | day: 1, hour: 0, minute: 0, second: 0, microsecond: {0, 6}}
    {start, DateTime.shift(start, month: 1)}
  end

  @doc "The process that keeps `standing_totals/4`'s sums, for the platform supervisor."
  def child_spec(opts), do: Lagrange.Metering.PeriodSums.child_spec(opts)

  @doc """
  Platform-funded tokens per tenant, each over its own half-open period, in
  one query: agents' token rows plus platform tools' credits in tokens, as
  `Lagrange.Metering.Actions.PeriodTotals` counts them. `periods` maps a
  `tenant_ref` to `{from, to}`; a tenant with nothing recorded sums to 0.
  For a page of tenants; `period_totals/4` is the one-tenant form.
  """
  @spec platform_tokens_by_tenant(%{String.t() => {DateTime.t(), DateTime.t()}}) ::
          %{String.t() => non_neg_integer()}
  def platform_tokens_by_tenant(periods) when map_size(periods) == 0, do: %{}

  def platform_tokens_by_tenant(periods) do
    import Ecto.Query

    {refs, bounds} = Enum.unzip(periods)
    {froms, tos} = Enum.unzip(bounds)
    token_units = Enum.map(Lagrange.Metering.ConsumptionRecord.token_units(), &to_string/1)
    weight = cache_read_weight()

    sums =
      from(r in "consumption_records",
        join:
          p in fragment(
            "SELECT * FROM unnest(?::text[], ?::timestamp[], ?::timestamp[]) AS p(ref, from_at, to_at)",
            type(^refs, {:array, :string}),
            type(^froms, {:array, :utc_datetime_usec}),
            type(^tos, {:array, :utc_datetime_usec})
          ),
        on: r.tenant_ref == p.ref and r.occurred_at >= p.from_at and r.occurred_at < p.to_at,
        where:
          r.tenant_ref in ^refs and r.funding_source == "platform_supplied" and
            r.occurred_at >= ^Enum.min(froms, DateTime) and
            r.occurred_at < ^Enum.max(tos, DateTime),
        group_by: r.tenant_ref,
        select:
          {r.tenant_ref,
           filter(
             sum(r.quantity),
             r.unit in ^token_units and r.backend_kind != "platform_tool"
           ),
           filter(
             sum(r.quantity),
             r.unit == "cached_input_tokens" and r.backend_kind != "platform_tool"
           ), filter(sum(r.credits), r.unit == "requests" and r.backend_kind == "platform_tool")}
      )
      |> Lagrange.Resource.repo().all()
      |> Map.new(fn {ref, tokens, cache_read, credits} ->
        {ref, {tokens, cache_read, credits}}
      end)

    Map.new(refs, fn ref ->
      {tokens, cache_read, credits} = Map.get(sums, ref, {nil, nil, nil})

      {ref,
       to_tokens(weighted_tokens(tokens, cache_read, weight)) +
         Lagrange.Metering.Actions.PeriodTotals.credit_tokens(credits || Decimal.new(0))}
    end)
  end

  @doc """
  Platform-funded tokens one application of `tenant_ref` spent over the
  half-open `[from, to)`, cache reads weighted (`metering/FR-043`): the
  figure its monthly cap is held against (`metering/FR-028`).
  """
  @spec project_tokens(String.t(), String.t(), DateTime.t(), DateTime.t()) :: non_neg_integer()
  def project_tokens(tenant_ref, project_ref, from, to) do
    require Ash.Expr
    require Ash.Query

    token_units = Lagrange.Metering.ConsumptionRecord.token_units()

    {:ok, sums} =
      Lagrange.Metering.ConsumptionRecord
      |> Ash.Query.filter(
        tenant_ref == ^tenant_ref and project_ref == ^project_ref and unit in ^token_units and
          funding_source == :platform_supplied and occurred_at >= ^from and occurred_at < ^to
      )
      |> Ash.aggregate(
        [
          {:tokens, :sum, field: :quantity},
          {:cache_read, :sum,
           field: :quantity, query: [filter: Ash.Expr.expr(unit == :cached_input_tokens)]}
        ],
        authorize?: false
      )

    to_tokens(weighted_tokens(sums.tokens, sums.cache_read))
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

  alias Lagrange.Metering.Workers.MeteringWriter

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

  @doc """
  Enqueues one call's units in one insert (`metering/FR-039`); a refused insert
  makes each of them a gap. A replayed job collapses at the writer's upsert.
  """
  @spec enqueue_units([map()]) :: :ok
  def enqueue_units(units) do
    units |> Enum.map(&MeteringWriter.new_unit/1) |> Oban.insert_all()
    :ok
  rescue
    error -> Enum.each(units, &discard_unit(&1, error))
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
    case Lagrange.Metering.record_accounting_gap(attrs, authorize?: false) do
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
  paths that consult it, as the packages name them under their app env
  `spend_bound_consulters`, or `config :lagrange_kernel, :spend_bound_consulters`
  in their place. A bound no write path consults is dormant and is not listed.
  """
  @spec spend_bounds() :: %{atom() => %{consulted_by: [module()]}}
  def spend_bounds do
    consulters =
      case Lagrange.Config.fetch_env(:lagrange_kernel, :spend_bound_consulters) do
        {:ok, configured} -> configured
        :error -> Lagrange.Config.gathered(:spend_bound_consulters)
      end

    for bound <- [:run_budget, :hard_limit],
        callers = Enum.flat_map(consulters, &if(elem(&1, 0) == bound, do: elem(&1, 1), else: [])),
        callers != [],
        into: %{},
        do: {bound, %{consulted_by: callers}}
  end

  @doc "What `run` has spent: `Lagrange.Metering.Actions.RunSpend`."
  @spec run_spend(%{id: Ash.UUID.t(), spent_usd: Decimal.t()}) ::
          {:ok, Decimal.t()} | {:error, term()}
  def run_spend(run), do: Lagrange.Metering.Actions.RunSpend.run(run)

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
    do: Lagrange.Metering.Changes.DeidentifyTenantRecords.surrogate_for(to_string(tenant_id))

  @doc """
  The spend authorisations matching `filter` (`tenant_ref`, optionally
  `run_ref`), oldest first; platform read.
  """
  @spec spend_authorizations!(keyword()) :: [Lagrange.Metering.SpendAuthorization.t()]
  def spend_authorizations!(filter) do
    filter = Keyword.take(filter, [:tenant_ref, :run_ref])

    list_spend_authorizations!(
      authorize?: false,
      query: [filter: filter, sort: [occurred_at: :asc]]
    )
  end
end
