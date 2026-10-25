defmodule Axonn.Billing.CurrentPeriodsTest do
  @moduledoc "`Axonn.Billing.current_periods/1`: a live subscription's period, or else the calendar month."
  # Sync: app_env -- the payments provider is set node-wide.
  use Axonn.Platform.DataCase, async: false

  import AxonnTestKit.Config, only: [with_config: 2]

  alias Axonn.Billing
  alias Axonn.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()

    plan =
      Billing.seed_plan!(
        %{
          key: "pro-#{System.unique_integer([:positive])}",
          tier: :pro,
          prices: %{"USD" => 2_500},
          included_tokens: 1_000
        },
        authorize?: false
      )

    %{tenant: tenant, plan: plan}
  end

  defp bills(provider), do: with_config(:axonn, [{Billing.Payments, provider: provider}])

  defp subscribe(tenant, plan, period_end) do
    Ash.Seed.seed!(Billing.Subscription, %{
      tenant_id: tenant.id,
      provider: "contract",
      subscription_ref: "sub-#{System.unique_integer([:positive])}",
      status: :active,
      plan_id: plan.id,
      currency: "USD",
      current_period_start: DateTime.add(period_end, -30, :day),
      current_period_end: period_end
    })
  end

  defp period(tenant), do: Map.fetch!(Billing.current_periods([tenant.id]), tenant.id)

  @tag subject: "Axonn.Billing.current_periods/1/live-subscription-period"
  test "a live subscription's period while billing is on", ctx do
    bills(AxonnPayments.Providers.Fake)
    subscription = subscribe(ctx.tenant, ctx.plan, DateTime.add(DateTime.utc_now(), 3, :day))

    assert period(ctx.tenant) ==
             {subscription.current_period_start, subscription.current_period_end}
  end

  @tag subject: "Axonn.Billing.current_periods/1/calendar-month-when-billing-off"
  test "the calendar month when billing is off, whatever is stored", ctx do
    bills(nil)
    subscribe(ctx.tenant, ctx.plan, DateTime.add(DateTime.utc_now(), 3, :day))

    assert period(ctx.tenant) == Billing.calendar_month()
  end

  @tag subject: "Axonn.Billing.current_periods/1/calendar-month-after-period-ends"
  test "the calendar month once the subscription's period has ended", ctx do
    bills(AxonnPayments.Providers.Fake)
    subscribe(ctx.tenant, ctx.plan, DateTime.add(DateTime.utc_now(), -60, :second))

    assert period(ctx.tenant) == Billing.calendar_month()
  end
end
