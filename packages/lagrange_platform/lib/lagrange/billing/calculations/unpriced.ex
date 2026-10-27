defmodule Lagrange.Billing.Calculations.Unpriced do
  @moduledoc """
  Whether a price-list row has prices but none in the release's currency, so
  it is not offered (`billing/FR-020`). A row with no prices is sold by
  contact, not unpriced.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:prices]

  @impl true
  def calculate(rows, _opts, _context) do
    currency = Lagrange.Billing.currency()
    Enum.map(rows, &(&1.prices != %{} and not Map.has_key?(&1.prices, currency)))
  end
end
