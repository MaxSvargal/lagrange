defmodule Lagrange.Billing.CacheReadCreditWeightTest.TenthRelease do
  @moduledoc false
  use Lagrange.Product

  identity do
    name("Tenth release")
    currency(:usd)
  end

  billing do
    cache_read_weight(0.1)
  end
end

defmodule Lagrange.Billing.CacheReadCreditWeightTest.FullRelease do
  @moduledoc false
  use Lagrange.Product

  identity do
    name("Full release")
    currency(:usd)
  end
end

defmodule Lagrange.Billing.CacheReadCreditWeightTest do
  @moduledoc """
  A product's cache-read weight in platform credit usage (`metering/FR-043`):
  period totals, incremental standing, per-tenant and project sums and the
  hard-limit standing agree with a full recount, and the renewal's overage
  counts the same weighted usage as the standing.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Billing
  alias Lagrange.Billing.CacheReadCreditWeightTest.{FullRelease, TenthRelease}
  alias Lagrange.Billing.{PeriodStanding, SubscriptionCharge, Subscriptions}
  alias Lagrange.Metering
  alias Lagrange.Platform.TestSupport.Generators

  @per_credit 50_000
  @project "app-cache-read"

  setup do
    with_config(:lagrange_billing, [{Billing.Payments, provider: PaymentProviders.Providers.Fake}])

    tenant = Generators.Tenancy.active_tenant()

    plan =
      Billing.seed_plan!(
        %{
          key: "pro-#{System.unique_integer([:positive])}",
          tier: :pro,
          prices: %{"USD" => 2_500},
          included_tokens: 125 * @per_credit
        },
        authorize?: false
      )

    now = DateTime.utc_now()

    subscription =
      Ash.Seed.seed!(Billing.Subscription, %{
        tenant_id: tenant.id,
        provider: "contract",
        subscription_ref: "sub-#{System.unique_integer([:positive])}",
        status: :active,
        plan_id: plan.id,
        currency: "USD",
        current_period_start: DateTime.add(now, -1, :day),
        current_period_end: DateTime.add(now, 29, :day)
      })

    {from, to} = Map.fetch!(Billing.current_periods([tenant.id]), tenant.id)
    ref = to_string(tenant.id)
    at = DateTime.add(now, -1, :hour)
    record(ref, at, :cached_input_tokens, 17_152_854)
    record(ref, at, :input_tokens, 922_928)

    %{
      tenant: tenant,
      plan: plan,
      subscription: subscription,
      ref: ref,
      at: at,
      from: from,
      to: to
    }
  end

  defp record(ref, at, unit, quantity, attrs \\ %{}) do
    {:ok, _} =
      Metering.record_consumption(
        Map.merge(
          %{
            source: "test",
            source_event_id: "evt-#{System.unique_integer([:positive])}",
            key_origin: :backend_reported,
            tenant_ref: ref,
            project_ref: @project,
            unit: unit,
            backend_kind: :delegated_cli,
            funding_source: :platform_supplied,
            measurement: :self_reported,
            quantity: Decimal.new(quantity),
            occurred_at: at
          },
          attrs
        ),
        actor: Generators.Accounts.platform_admin()
      )
  end

  # 3 image credits, 1,000,000 cache writes and 6 more cache reads bring the
  # incident's weighted agent tokens to 3,638,214, plus `input` ordinary ones;
  # 10,000,000 tenant-funded cache reads count for nothing.
  defp mixed(ctx, input) do
    record(ctx.ref, ctx.at, :cached_input_tokens, 10_000_000, %{funding_source: :tenant_supplied})
    record(ctx.ref, ctx.at, :cache_creation_tokens, 1_000_000)
    record(ctx.ref, ctx.at, :cached_input_tokens, 6)
    record(ctx.ref, ctx.at, :input_tokens, input)

    record(ctx.ref, ctx.at, :requests, 1, %{
      backend_kind: :platform_tool,
      measurement: :platform_observed,
      credits: Decimal.new(3),
      amount: Decimal.new("0.04"),
      currency: "USD"
    })
  end

  defp recount(ctx) do
    {:ok, totals} = Metering.period_totals(ctx.ref, ctx.from, ctx.to, authorize?: false)
    {:ok, standing} = Metering.standing_totals(ctx.ref, ctx.from, ctx.to)
    assert standing == totals

    assert Metering.platform_tokens_by_tenant(%{ctx.ref => {ctx.from, ctx.to}}) ==
             %{ctx.ref => totals.platform_supplied}

    assert Metering.project_tokens(ctx.ref, @project, ctx.from, ctx.to) ==
             totals.platform_supplied - totals.image_tokens

    totals
  end

  @tag scenario: "metering/FR-043/S1"
  test "cache reads count at the product's rate", ctx do
    with_config(:lagrange_kernel, %{product: TenthRelease})
    totals = recount(ctx)

    assert Decimal.equal?(Metering.credits(totals, @per_credit).exact, Decimal.new("52.764268"))
    assert totals.platform_supplied == 2_638_213
    assert totals.cache_read_tokens == 17_152_854

    assert {:ok, %PeriodStanding{used_credits: 52, included_credits: 125, hard_limit?: false}} =
             PeriodStanding.of(ctx.tenant)
  end

  @tag scenario: "metering/FR-043/S2"
  test "cache reads count at full rate when the product sets none", ctx do
    with_config(:lagrange_kernel, %{product: FullRelease})
    totals = recount(ctx)

    assert Decimal.equal?(Metering.credits(totals, @per_credit).exact, Decimal.new("361.51564"))
    assert totals.platform_supplied == 18_075_782
  end

  @tag scenario: "metering/FR-043/S3"
  @tag subject: "metering/FR-043/S3/hard-limit-at-weighted-allowance"
  test "the hard limit falls at the allowance in weighted usage", ctx do
    with_config(:lagrange_kernel, %{product: TenthRelease})
    mixed(ctx, 2_461_785)

    assert {:ok, %PeriodStanding{used_credits: 124, hard_limit?: false}} =
             PeriodStanding.of(ctx.tenant)

    record(ctx.ref, ctx.at, :input_tokens, 1)
    totals = recount(ctx)
    assert totals.platform_supplied == 125 * @per_credit
    assert totals.tenant_supplied == 10_000_000
    assert totals.cache_read_tokens == 17_152_860

    assert {:ok, %PeriodStanding{used_credits: 125, included_credits: 125, hard_limit?: true}} =
             PeriodStanding.of(ctx.tenant)
  end

  @tag scenario: "metering/FR-043/S3"
  @tag subject: "metering/FR-043/S3/renewal-overage-weighted"
  test "the renewal's overage counts the standing's weighted usage", ctx do
    with_config(:lagrange_kernel, %{product: TenthRelease})
    Ash.Seed.update!(ctx.plan, %{overage_prices: %{"USD" => 20}})

    subscription =
      Ash.Seed.update!(ctx.subscription, %{converted_at: DateTime.add(ctx.at, -1, :hour)})

    mixed(ctx, 2_461_786 + @per_credit)
    totals = recount(ctx)
    assert totals.platform_supplied == 126 * @per_credit
    assert Decimal.equal?(totals.image_credits, 3)

    assert {:ok, %PeriodStanding{used_credits: 126, included_credits: 125, hard_limit?: false}} =
             PeriodStanding.of(ctx.tenant)

    assert {:ok, _renewed} =
             Subscriptions.renew(subscription, DateTime.add(subscription.current_period_end, 1))

    assert [%SubscriptionCharge{overage_credits: 1, overage_amount: 20, amount: 2_520} = charge] =
             SubscriptionCharge
             |> Ash.Query.filter(kind == :renewal)
             |> Ash.Query.set_tenant(ctx.tenant.id)
             |> Ash.read!(authorize?: false)

    with_config(:lagrange_kernel, %{product: FullRelease})

    assert %SubscriptionCharge{overage_credits: 1, amount: 2_520} =
             Ash.get!(SubscriptionCharge, charge.id, tenant: ctx.tenant.id, authorize?: false)
  end
end
