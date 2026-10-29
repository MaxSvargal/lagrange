defmodule Lagrange.Metering.Calculations.PeriodPlatformTokens do
  @moduledoc """
  Platform-funded tokens each tenant consumed this calendar month, as
  Tenant's `period_platform_tokens` when no billing extension sets its own
  (`admin-console/FR-006`).
  """
  use Ash.Resource.Calculation

  @impl true
  def calculate(tenants, _opts, _context) do
    month = Lagrange.Metering.calendar_month()

    totals =
      tenants
      |> Map.new(&{to_string(&1.id), month})
      |> Lagrange.Metering.platform_tokens_by_tenant()

    Enum.map(tenants, &Map.get(totals, to_string(&1.id), 0))
  end
end
