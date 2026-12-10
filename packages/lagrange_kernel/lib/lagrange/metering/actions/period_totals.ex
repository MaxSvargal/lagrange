defmodule Lagrange.Metering.Actions.PeriodTotals do
  @moduledoc """
  A tenant's token consumption over `[from, to)`, one sum per funding source,
  in one query. A record at exactly `to` belongs to the next period.

  Agents' tokens are their token rows; a platform tool's call counts as its
  credits in tokens (`billing/FR-010`), so its own token rows are never
  counted. `platform_supplied` holds both, its cache reads weighted by the
  product (`metering/FR-043`); `agent_tokens` is the agents' weighted share
  unrounded, `cache_read_tokens` their raw cache reads; `image_tokens`,
  `image_credits` and `images` break the platform tools' share out.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  require Ash.Expr
  require Ash.Query

  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.Tenancy.Plans

  @sources [:platform_supplied, :tenant_supplied, :subscription_supplied, :harness_supplied]

  @impl true
  def run(input, _opts, _context) do
    %{tenant_ref: tenant_ref, from: from, to: to} = input.arguments

    with {:ok, sums} <- sums(tenant_ref, from, to), do: {:ok, totals(sums)}
  end

  @doc """
  The raw sums `totals/1` derives from, over `[from, to)`. `inserted: {after,
  before}` counts only the rows inserted in `[after, before)`, either end
  `nil` for open; two such sums add (`add/2`) to the sum of their union.
  """
  @spec sums(String.t(), DateTime.t(), DateTime.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def sums(tenant_ref, from, to, opts \\ []) do
    token_units = ConsumptionRecord.token_units()

    agents =
      for source <- @sources do
        {source, :sum,
         field: :quantity,
         default: 0,
         query: [
           filter:
             Ash.Expr.expr(
               funding_source == ^source and unit in ^token_units and
                 backend_kind != :platform_tool
             )
         ]}
      end

    tools = Ash.Expr.expr(backend_kind == :platform_tool and unit == :requests)

    cache_read =
      Ash.Expr.expr(
        funding_source == :platform_supplied and unit == :cached_input_tokens and
          backend_kind != :platform_tool
      )

    aggregates =
      agents ++
        [
          {:cache_read, :sum, field: :quantity, default: 0, query: [filter: cache_read]},
          {:image_credits, :sum, field: :credits, default: 0, query: [filter: tools]},
          {:images, :count, query: [filter: tools]}
        ]

    ConsumptionRecord
    |> Ash.Query.filter(
      tenant_ref == ^tenant_ref and occurred_at >= ^from and occurred_at < ^to and
        is_nil(credit_reservation_id)
    )
    |> inserted(Keyword.get(opts, :inserted, {nil, nil}))
    |> Ash.aggregate(aggregates, authorize?: false)
    |> case do
      {:ok, sums} -> {:ok, Map.new(sums, fn {key, sum} -> {key, decimal(sum)} end)}
      error -> error
    end
  end

  defp inserted(query, {after_at, before_at}) do
    query
    |> then(&if after_at, do: Ash.Query.filter(&1, inserted_at >= ^after_at), else: &1)
    |> then(&if before_at, do: Ash.Query.filter(&1, inserted_at < ^before_at), else: &1)
  end

  @doc "Two `sums/4` added, key by key."
  @spec add(map(), map()) :: map()
  def add(a, b), do: Map.merge(a, b, fn _key, x, y -> Decimal.add(x, y) end)

  @doc "The period's totals from its `sums/4`."
  @spec totals(map()) :: map()
  def totals(sums) do
    credits = sums[:image_credits] || Decimal.new(0)
    image_tokens = credit_tokens(credits)
    agent_tokens = Lagrange.Metering.weighted_tokens(sums[:platform_supplied], sums[:cache_read])

    @sources
    |> Map.new(&{&1, to_integer(sums[&1])})
    |> Map.put(:platform_supplied, to_integer(agent_tokens) + image_tokens)
    |> Map.merge(%{
      agent_tokens: agent_tokens,
      cache_read_tokens: to_integer(sums[:cache_read]),
      image_tokens: image_tokens,
      image_credits: credits,
      images: to_integer(sums[:images])
    })
  end

  @doc "Credits as the tokens billing counts, rounded down."
  @spec credit_tokens(Decimal.t()) :: non_neg_integer()
  def credit_tokens(credits),
    do: credits |> Decimal.mult(Plans.tokens_per_credit()) |> to_integer()

  defp decimal(nil), do: Decimal.new(0)
  defp decimal(%Decimal{} = sum), do: sum
  defp decimal(sum) when is_integer(sum), do: Decimal.new(sum)

  defp to_integer(nil), do: 0
  defp to_integer(%Decimal{} = sum), do: sum |> Decimal.round(0, :down) |> Decimal.to_integer()
  defp to_integer(sum) when is_integer(sum), do: sum
end
