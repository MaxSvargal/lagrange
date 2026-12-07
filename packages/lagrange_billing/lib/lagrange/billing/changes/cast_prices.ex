defmodule Lagrange.Billing.Changes.CastPrices do
  @moduledoc """
  Writes `prices` and `overage_prices` keyed by upper-case ISO 4217 code,
  each a non-negative integer in the currency's minor unit (`billing/FR-020`,
  `billing/FR-004`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context),
    do: Enum.reduce([:prices, :overage_prices], changeset, &cast_field/2)

  defp cast_field(field, changeset) do
    case Ash.Changeset.fetch_change(changeset, field) do
      {:ok, prices} when is_map(prices) ->
        case cast(prices) do
          {:ok, cast} ->
            Ash.Changeset.force_change_attribute(changeset, field, cast)

          {:error, message} ->
            Ash.Changeset.add_error(changeset, field: field, message: message)
        end

      _unchanged ->
        changeset
    end
  end

  defp cast(prices) do
    Enum.reduce_while(prices, {:ok, %{}}, fn {currency, amount}, {:ok, acc} ->
      code = PaymentProviders.Money.normalize(currency)

      cond do
        not Regex.match?(~r/\A[A-Z]{3}\z/, code) ->
          {:halt, {:error, "#{inspect(currency)} is no ISO 4217 currency code"}}

        not (is_integer(amount) and amount >= 0) ->
          {:halt, {:error, "#{code} must be a non-negative integer of minor units"}}

        true ->
          {:cont, {:ok, Map.put(acc, code, amount)}}
      end
    end)
  end
end
