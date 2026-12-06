defmodule Lagrange.Contract.ReserveCredits.Support do
  @moduledoc false

  alias Lagrange.Platform.TestSupport.Generators

  @tokens_per_credit 50_000

  def plan!(key, included_credits, overage \\ %{}) do
    Lagrange.Billing.seed_plan!(
      %{
        key: key,
        tier: if(key == "free", do: :free, else: :pro),
        prices: %{"USD" => 2500},
        overage_prices: overage,
        included_tokens: included_credits && included_credits * @tokens_per_credit
      },
      authorize?: false
    )
  end

  def subscribe!(tenant, plan) do
    now = DateTime.utc_now()

    Ash.Seed.seed!(Lagrange.Billing.Subscription, %{
      tenant_id: tenant.id,
      plan_id: plan.id,
      provider: "contract",
      status: :active,
      currency: "USD",
      current_period_start: DateTime.add(now, -1, :day),
      current_period_end: DateTime.add(now, 29, :day)
    })

    Lagrange.Tenancy.derive_tenant_plan!(
      Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false),
      authorize?: false
    )

    Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false)
  end

  def grant!(tenant, credits, expires_at) do
    Lagrange.Billing.grant_credits!(
      %{
        tenant_id: tenant.id,
        pack_key: "contract",
        credits: credits,
        expires_at: expires_at,
        provider: "contract",
        payment_ref: "pay-#{System.unique_integer([:positive])}",
        amount: credits,
        currency: "USD"
      },
      tenant: tenant.id,
      authorize?: false
    )
  end

  def days(n), do: DateTime.add(DateTime.utc_now(), n, :day)

  def consume!(tenant, credits, opts \\ []) do
    Lagrange.Metering.ConsumptionRecord
    |> Ash.Changeset.for_create(
      :record,
      Map.merge(
        %{
          source: "contract",
          source_event_id: "contract:#{System.unique_integer([:positive])}",
          key_origin: :platform_synthesized,
          tenant_ref: tenant.id,
          quantity: Decimal.new(credits * @tokens_per_credit),
          unit: :input_tokens,
          backend_kind: :delegated_cli,
          funding_source: :platform_supplied,
          measurement: :self_reported,
          occurred_at: DateTime.utc_now()
        },
        Map.new(opts)
      ),
      actor: Generators.Accounts.platform_admin()
    )
    |> Ash.create!()
  end

  def left(grant),
    do:
      Ash.get!(Lagrange.Billing.CreditGrant, grant.id, tenant: grant.tenant_id, authorize?: false).credits_left

  def standing!(tenant), do: Lagrange.Billing.period_standing!(tenant.id)
end
