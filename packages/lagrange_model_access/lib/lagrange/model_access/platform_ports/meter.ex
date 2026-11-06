defmodule Lagrange.Platform.Ports.Meter do
  @moduledoc "`Lagrange.Engine.Meter` over `Lagrange.Metering` and `Lagrange.Billing` (`engine/FR-442`)."
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]
  @behaviour Lagrange.Engine.Meter

  alias Lagrange.Metering
  alias Lagrange.Tenancy.Plans

  @impl true
  defdelegate run_spend(run), to: Metering

  @impl true
  defdelegate period_standing(tenant_id), to: Lagrange.Billing

  @impl true
  defdelegate spend_authorizations!(filter), to: Metering

  @impl true
  def record_spend_authorization(attrs),
    do: Metering.record_spend_authorization(attrs, authorize?: false)

  @impl true
  defdelegate plan(name), to: Plans, as: :cast

  @impl true
  defdelegate plans, to: Plans, as: :keys

  @impl true
  defdelegate paid_plan?(plan), to: Plans, as: :paid?

  @impl true
  defdelegate token_units, to: Metering.ConsumptionRecord

  @impl true
  defdelegate usd_per_credit, to: Plans
end
