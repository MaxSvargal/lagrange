defmodule Lagrange.Billing.PlanChangePaidTest do
  @moduledoc """
  `Subscription.change_plan` for an upgrade, as an example table from `billing/FR-003`: the
  prorated difference is charged, and the plan changes only once that charge is confirmed paid;
  any other charge, or that charge unpaid, leaves the plan as it was with the reason shown.
  "That charge" is the plan change's charge, for the plan asked for, of this subscription, in its
  current period (`billing/FR-029/S3`: an upgrade halfway through the period is paid for that
  period).
  """
  # guards: billing/FR-003
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Billing
  alias Lagrange.Platform.TestSupport.Generators

  @day 86_400

  # Each row: the charges stored (kind, the plan it paid for, its period, its state, whose it is)
  # and whether the subscription, on Pro halfway through its period, moves to Business.
  @rows [
    {"its paid charge moves the plan", [{:plan_change, :business, :this, :paid, :own}], :moves},
    {"its pending charge leaves the plan", [{:plan_change, :business, :this, :pending, :own}],
     :stays},
    {"its declined charge leaves the plan", [{:plan_change, :business, :this, :declined, :own}],
     :stays},
    {"a paid charge for another plan leaves the plan",
     [{:plan_change, :enterprise, :this, :paid, :own}], :stays},
    {"a paid charge of an earlier period leaves the plan",
     [{:plan_change, :business, :earlier, :paid, :own}], :stays},
    {"a paid renewal charge of the period leaves the plan",
     [{:renewal, :business, :this, :paid, :own}], :stays},
    {"another subscription's paid charge leaves the plan",
     [{:plan_change, :business, :this, :paid, :other}], :stays},
    {"no charge leaves the plan", [], :stays},
    {"another tenant's paid charge under this subscription's id leaves the plan",
     [{:plan_change, :business, :this, :paid, :other_tenant}], :stays}
  ]

  setup do
    with_config(:lagrange_billing, [{Billing.Payments, provider: PaymentProviders.Providers.Fake}])

    %{
      tenant: Generators.Tenancy.active_tenant(),
      other_tenant: Generators.Tenancy.active_tenant(),
      plans: %{
        pro: plan!(:pro, 2_500),
        business: plan!(:business, 5_000),
        enterprise: plan!(:enterprise, 9_000)
      }
    }
  end

  for {{name, charges, outcome}, index} <- Enum.with_index(@rows) do
    @tag subject: "Lagrange.Billing.Changes.ChangePlan.change/3/upgrade-#{index + 1}"
    test "an upgrade: #{name}", ctx do
      subscription = subscribe!(ctx)
      for charge <- unquote(Macro.escape(charges)), do: charge!(ctx, subscription, charge)

      result =
        subscription
        |> Ash.Changeset.for_update(:change_plan, %{plan_id: ctx.plans.business.id},
          authorize?: false
        )
        |> Ash.update()

      kept = Ash.get!(Billing.Subscription, subscription.id, authorize?: false)

      case unquote(outcome) do
        :moves ->
          assert {:ok, moved} = result
          assert moved.plan_id == ctx.plans.business.id
          assert kept.plan_id == ctx.plans.business.id

        :stays ->
          assert {:error, error} = result
          assert [%{field: :plan_id, message: message}] = error.errors
          assert is_binary(message) and String.trim(message) != ""
          assert kept.plan_id == ctx.plans.pro.id
      end
    end
  end

  defp plan!(tier, price) do
    Billing.seed_plan!(
      %{
        key: "#{tier}-#{System.unique_integer([:positive])}",
        tier: tier,
        prices: %{"USD" => price},
        included_tokens: 1_000
      },
      authorize?: false
    )
  end

  # Pro, halfway through a thirty-day period, so moving to Business costs a prorated difference.
  defp subscribe!(ctx) do
    now = DateTime.utc_now()

    Ash.Seed.seed!(Billing.Subscription, %{
      tenant_id: ctx.tenant.id,
      provider: "contract",
      subscription_ref: "sub-#{System.unique_integer([:positive])}",
      method_ref: "method-saved",
      status: :active,
      plan_id: ctx.plans.pro.id,
      currency: "USD",
      current_period_start: DateTime.add(now, -15 * @day, :second),
      current_period_end: DateTime.add(now, 15 * @day, :second)
    })
  end

  defp charge!(ctx, subscription, {kind, plan, period, state, whose}) do
    period_start =
      case period do
        :this -> subscription.current_period_start
        :earlier -> DateTime.add(subscription.current_period_start, -30 * @day, :second)
      end

    Ash.Seed.seed!(Billing.SubscriptionCharge, %{
      tenant_id: if(whose == :other_tenant, do: ctx.other_tenant.id, else: ctx.tenant.id),
      subscription_id: if(whose == :other, do: Ash.UUID.generate(), else: subscription.id),
      kind: kind,
      plan_id: ctx.plans[plan].id,
      key: "#{kind}-#{System.unique_integer([:positive])}",
      period_start: period_start,
      attempt: 1,
      amount: 1_250,
      currency: "USD",
      provider: "contract",
      state: state,
      paid_at: if(state == :paid, do: DateTime.utc_now())
    })
  end
end
