defmodule Lagrange.Billing.Calculations.PeriodPlatformTokens do
  @moduledoc """
  Platform-funded tokens each tenant consumed in its current billing period,
  as Tenant's `period_platform_tokens` (`admin-console/FR-006`).

  Batched: two queries per page of tenants (`Lagrange.Billing.current_periods/1`,
  then `Lagrange.Metering.platform_tokens_by_tenant/1`), not two per row.
  """
  @moduledoc tier: :public
  use Ash.Resource.Calculation

  @impl true
  def calculate(tenants, _opts, _context) do
    totals =
      tenants
      |> Enum.map(& &1.id)
      |> Lagrange.Billing.current_periods()
      |> Map.new(fn {id, period} -> {to_string(id), period} end)
      |> Lagrange.Metering.platform_tokens_by_tenant()

    Enum.map(tenants, &Map.get(totals, to_string(&1.id), 0))
  end
end
