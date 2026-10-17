defmodule Axonn.Metering.Actions.PeriodTotals do
  @moduledoc """
  A tenant's token consumption over `[from, to)`, one sum per funding source,
  in one query. A record at exactly `to` belongs to the next period.

  Agents' tokens are their token rows; a platform tool's call counts as its
  credits in tokens (`billing/FR-010`), so its own token rows are never
  counted. `platform_supplied` holds both; `image_tokens`, `image_credits`
  and `images` break the platform tools' share out.
  """
  use Ash.Resource.Actions.Implementation

  require Ash.Expr
  require Ash.Query

  alias Axonn.Metering.ConsumptionRecord
  alias Axonn.Tenancy.Plans

  @sources [:platform_supplied, :tenant_supplied, :subscription_supplied, :harness_supplied]

  @impl true
  def run(input, _opts, _context) do
    %{tenant_ref: tenant_ref, from: from, to: to} = input.arguments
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

    aggregates =
      agents ++
        [
          {:image_credits, :sum, field: :credits, default: 0, query: [filter: tools]},
          {:images, :count, query: [filter: tools]}
        ]

    ConsumptionRecord
    |> Ash.Query.filter(tenant_ref == ^tenant_ref and occurred_at >= ^from and occurred_at < ^to)
    |> Ash.aggregate(aggregates, authorize?: false)
    |> case do
      {:ok, sums} -> {:ok, totals(sums)}
      error -> error
    end
  end

  defp totals(sums) do
    credits = Decimal.new(sums[:image_credits] || 0)
    image_tokens = credit_tokens(credits)

    @sources
    |> Map.new(&{&1, to_integer(sums[&1])})
    |> Map.update!(:platform_supplied, &(&1 + image_tokens))
    |> Map.merge(%{
      image_tokens: image_tokens,
      image_credits: credits,
      images: sums[:images] || 0
    })
  end

  @doc "Credits as the tokens billing counts, rounded down."
  @spec credit_tokens(Decimal.t()) :: non_neg_integer()
  def credit_tokens(credits),
    do: credits |> Decimal.mult(Plans.tokens_per_credit()) |> to_integer()

  defp to_integer(nil), do: 0
  defp to_integer(%Decimal{} = sum), do: sum |> Decimal.round(0, :down) |> Decimal.to_integer()
  defp to_integer(sum) when is_integer(sum), do: sum
end
