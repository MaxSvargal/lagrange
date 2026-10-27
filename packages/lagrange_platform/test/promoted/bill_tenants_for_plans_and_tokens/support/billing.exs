defmodule Lagrange.Promoted.BillTenantsForPlansAndTokens.Billing.Support do
  @moduledoc """
  What the billing graders share: a plan, a seeded subscription, and
  consumption.
  """

  alias Lagrange.Platform.TestSupport.Generators

  @included 1_000

  def included_tokens, do: @included

  @doc "Turns billing on for the test, through the SDK's fake payments provider."
  def use_payments do
    LagrangeTestKit.Config.with_config(:lagrange_platform, [
      {Lagrange.Billing.Payments, provider: LagrangePayments.Providers.Fake}
    ])
  end

  @doc "The paid plan every grader subscribes to, with a small allowance."
  def plan!(key \\ "team", included \\ @included) do
    Lagrange.Billing.seed_plan!(
      %{
        key: key,
        tier: :pro,
        prices: %{"USD" => 2500},
        included_tokens: included
      },
      authorize?: false
    )
  end

  @doc "Seeds `tenant`'s subscription to `plan` and derives the tenant's plan."
  def subscribe!(tenant, plan, status \\ :active) do
    now = DateTime.utc_now()

    Ash.Seed.seed!(Lagrange.Billing.Subscription, %{
      tenant_id: tenant.id,
      plan_id: plan.id,
      provider: "contract",
      status: status,
      currency: "USD",
      current_period_start: DateTime.add(now, -1, :day),
      current_period_end: DateTime.add(now, 29, :day)
    })

    derive!(tenant)
    subscription!(tenant)
  end

  @doc "Moves `tenant`'s subscription to `status` and derives the tenant's plan."
  def set_status!(tenant, status) do
    Ash.Seed.update!(subscription!(tenant), %{status: status})
    derive!(tenant)
    subscription!(tenant)
  end

  defp derive!(tenant) do
    Lagrange.Tenancy.derive_tenant_plan!(tenant!(tenant), authorize?: false)
  end

  def subscription!(tenant) do
    Lagrange.Billing.Subscription
    |> Ash.Query.set_tenant(tenant.id)
    |> Ash.read_one!(authorize?: false)
  end

  def tenant!(tenant), do: Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false)

  @doc "Records `tokens` input tokens for `tenant` at `at`, funded by `funding`."
  def consume!(tenant, tokens, funding \\ :platform_supplied, at \\ DateTime.utc_now()) do
    Lagrange.Metering.ConsumptionRecord
    |> Ash.Changeset.for_create(
      :record,
      %{
        source: "contract",
        source_event_id: "contract:#{System.unique_integer([:positive])}",
        key_origin: :platform_synthesized,
        tenant_ref: tenant.id,
        quantity: Decimal.new(tokens),
        unit: :input_tokens,
        backend_kind: :delegated_cli,
        funding_source: funding,
        measurement: :self_reported,
        occurred_at: at
      },
      actor: Generators.Accounts.platform_admin()
    )
    |> Ash.create!()
  end
end
