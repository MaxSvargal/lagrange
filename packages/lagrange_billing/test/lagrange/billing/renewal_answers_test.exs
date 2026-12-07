defmodule Lagrange.Billing.RenewalAnswersTest do
  @moduledoc """
  What `Subscription.renew` does with the provider's answer for the period it renews, as an
  example table whose numbers come from the billing spec, not from the code:

  - `billing/FR-006`: a declined charge makes the subscription past due on its plan, retried one
    day later, then three days later, then when the grace period ends seven days after the
    renewed period began, each under a new attempt; a charge that needs the customer's confirmation
    gives the provider's link instead of a retry; paid terms end only when the grace period ends
    unpaid; while the subscription lives, its next attempt or renewal is scheduled (`FR-006/S1`).
  - `billing/FR-004`: a period is never charged twice, so a paid charge of the period settles it
    whichever attempt paid, and an answer already applied is not applied again.
  - `billing/FR-029`: a paid period's successor starts at the old period's end; a cancellation
    takes effect at the period's end.
  - `billing/FR-003`: the plan moves only by a paid charge, onto the plan that charge paid for.
  """
  # guards: billing/FR-006
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Billing
  alias Lagrange.Platform.TestSupport.Generators
  alias PaymentProviders.Renewal

  @hour 3_600
  @day 86_400
  @grace 7 * @day

  # The failure fields of a subscription already past due, so a row can see them cleared or kept.
  @was_past_due %{
    status: :past_due,
    retry_at: :earlier_retry,
    action_url: "https://pay.test/earlier",
    failure_reason: "an earlier decline"
  }

  # Each row: the subscription (its status, `renewal_attempt`, and how long before now its period
  # ended), the charges stored for it, and what the renewal leaves. `retry_at` is `{:after, days}`
  # from now, `:grace_end` (the period's end plus seven days), `:kept` or `nil`; `period` is
  # `:same` or `:next` (the next period starts at the old period's end); `reason` is the charge's
  # reason, `:shown` (some text for the tenant) or `nil`; `:any` is not checked.
  @rows [
    {"a first declined charge: past due on its plan, a new attempt one day later",
     %{status: :active, attempt: 1, ended: @hour},
     [{:renewal, :this, 1, :declined, reason: "card expired"}],
     %{status: :past_due, attempt: 2, retry_at: {:after, 1}, url: nil, reason: "card expired"}},
    {"a second declined charge: a new attempt three days later",
     Map.merge(@was_past_due, %{attempt: 2, ended: @hour}), [{:renewal, :this, 2, :declined, []}],
     %{status: :past_due, attempt: 3, retry_at: {:after, 3}, url: nil, reason: :shown}},
    {"a third declined charge: the last attempt when the grace period ends",
     Map.merge(@was_past_due, %{attempt: 3, ended: @hour}), [{:renewal, :this, 3, :declined, []}],
     %{status: :past_due, attempt: 4, retry_at: :grace_end, url: nil, reason: :shown}},
    {"a declined charge an hour before the grace period ends: no retry after it",
     %{status: :active, attempt: 1, ended: @grace - @hour}, [{:renewal, :this, 1, :declined, []}],
     %{status: :past_due, attempt: 2, retry_at: :grace_end, url: nil, reason: :shown}},
    {"a declined charge once the grace period has ended: the paid terms end",
     Map.merge(@was_past_due, %{attempt: 4, ended: @grace + 60}),
     [{:renewal, :this, 4, :declined, []}], %{status: :canceled}},
    {"a charge that needs confirmation: past due with the provider's link until the grace period ends",
     %{status: :active, attempt: 1, ended: @hour},
     [{:renewal, :this, 1, :requires_action, action_url: "https://pay.test/confirm"}],
     %{
       status: :past_due,
       attempt: :any,
       retry_at: :grace_end,
       url: "https://pay.test/confirm",
       reason: :shown
     }},
    {"a charge that needs confirmation once the grace period has ended: the paid terms end",
     Map.merge(@was_past_due, %{attempt: 4, ended: @grace + 60}),
     [{:renewal, :this, 4, :requires_action, action_url: "https://pay.test/confirm"}],
     %{status: :canceled}},
    {"a paid charge: active on the next period from the old end, the failure cleared",
     Map.merge(@was_past_due, %{attempt: 2, ended: @hour}), [{:renewal, :this, 2, :paid, []}],
     %{status: :active, period: :next, plan: :pro, retry_at: nil, url: nil, reason: nil}},
    {"a paid charge for another plan: the next period is on the plan it paid for",
     %{status: :active, attempt: 1, ended: @hour}, [{:renewal, :this, 1, :paid, plan: :business}],
     %{status: :active, period: :next, plan: :business}},
    {"a paid charge of a subscription set to cancel: it ends at the period's end, the failure cleared",
     Map.merge(@was_past_due, %{attempt: 2, ended: @hour, cancel: true}),
     [{:renewal, :this, 2, :paid, []}],
     %{status: :canceled, period: :same, retry_at: nil, url: nil, reason: nil}},
    {"an earlier attempt's paid charge settles the period over the current attempt's decline",
     Map.merge(@was_past_due, %{attempt: 2, ended: @hour}),
     [{:renewal, :this, 2, :declined, []}, {:renewal, :this, 1, :paid, []}],
     %{status: :active, period: :next, retry_at: nil}},
    {"an earlier attempt's decline is not applied again",
     Map.merge(@was_past_due, %{attempt: 2, ended: @hour}), [{:renewal, :this, 1, :declined, []}],
     %{status: :past_due, attempt: 2, retry_at: :kept, period: :same}},
    {"an earlier period's decline is not this period's answer",
     %{status: :active, attempt: 1, ended: @hour}, [{:renewal, :earlier, 1, :declined, []}],
     %{status: :active, attempt: 1, retry_at: nil, period: :same}},
    {"a declined plan-change charge of the period is not the renewal's answer",
     %{status: :active, attempt: 1, ended: @hour}, [{:plan_change, :this, 1, :declined, []}],
     %{status: :active, attempt: 1, retry_at: nil, period: :same}},
    {"another subscription's declined charge is not this one's answer",
     %{status: :active, attempt: 1, ended: @hour},
     [{:renewal, :this, 1, :declined, subscription: :other}],
     %{status: :active, attempt: 1, retry_at: nil, period: :same}},
    {"past due with no answer yet inside the grace period: still past due on its plan",
     Map.merge(@was_past_due, %{attempt: 2, ended: @hour}), [{:renewal, :this, 2, :pending, []}],
     %{status: :past_due, attempt: 2, retry_at: :kept, period: :same, plan: :pro}},
    {"past due with no answer once the grace period has ended: the paid terms end",
     Map.merge(@was_past_due, %{attempt: 4, ended: @grace + 60}), [], %{status: :canceled}},
    {"an ended subscription is not renewed by a paid charge",
     %{status: :canceled, attempt: 1, ended: @hour}, [{:renewal, :this, 1, :paid, []}],
     %{status: :canceled, period: :same}},
    {"another tenant's declined charge under this subscription's id is not this one's answer",
     %{status: :active, attempt: 1, ended: @hour},
     [{:renewal, :this, 1, :declined, tenant: :other}],
     %{status: :active, attempt: 1, retry_at: nil, period: :same}}
  ]

  setup do
    with_config(:lagrange_billing, [{Billing.Payments, provider: PaymentProviders.Providers.Fake}])

    %{
      tenant: Generators.Tenancy.active_tenant(),
      other_tenant: Generators.Tenancy.active_tenant(),
      plans: %{pro: plan!(:pro, 2_500), business: plan!(:business, 5_000)}
    }
  end

  for {{name, subscription, charges, expected}, index} <- Enum.with_index(@rows) do
    @tag subject: "Lagrange.Billing.Changes.Renew.change/3/answer-#{index + 1}"
    test name, ctx do
      now = DateTime.utc_now()
      subscription = subscribe!(ctx, unquote(Macro.escape(subscription)), now)
      for charge <- unquote(Macro.escape(charges)), do: charge!(ctx, subscription, charge)

      renewed =
        subscription
        |> Ash.Changeset.for_update(:renew, %{}, authorize?: false)
        |> Ash.update!()

      check!(unquote(Macro.escape(expected)), subscription, renewed, ctx, now)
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

  defp subscribe!(ctx, row, now) do
    period_end = DateTime.add(now, -row.ended, :second)

    Ash.Seed.seed!(Billing.Subscription, %{
      tenant_id: ctx.tenant.id,
      provider: "contract",
      subscription_ref: "sub-#{System.unique_integer([:positive])}",
      method_ref: "method-saved",
      status: row.status,
      plan_id: ctx.plans.pro.id,
      currency: "USD",
      renewal_attempt: row.attempt,
      cancel_at_period_end: Map.get(row, :cancel, false),
      current_period_start: DateTime.add(period_end, -30 * @day, :second),
      current_period_end: period_end,
      retry_at: if(row[:retry_at], do: DateTime.add(now, -@hour, :second)),
      action_url: row[:action_url],
      failure_reason: row[:failure_reason]
    })
  end

  defp charge!(ctx, subscription, {kind, period, attempt, state, opts}) do
    period_start =
      case period do
        :this -> subscription.current_period_end
        :earlier -> subscription.current_period_start
      end

    subscription_id =
      if opts[:subscription] == :other, do: Ash.UUID.generate(), else: subscription.id

    # A renewal attempt's key (`billing/FR-004`: from the subscription, the period and the
    # attempt); a charge of another kind keys its own id the same way, so only its kind differs.
    key_id = if kind == :renewal, do: subscription_id, else: Ash.UUID.generate()

    tenant = if opts[:tenant] == :other, do: ctx.other_tenant, else: ctx.tenant

    Ash.Seed.seed!(Billing.SubscriptionCharge, %{
      tenant_id: tenant.id,
      subscription_id: subscription_id,
      kind: kind,
      plan_id: ctx.plans[Keyword.get(opts, :plan, :pro)].id,
      key: Renewal.key(key_id, period_start, attempt),
      period_start: period_start,
      attempt: attempt,
      amount: 2_500,
      currency: "USD",
      provider: "contract",
      state: state,
      action_url: opts[:action_url],
      reason: opts[:reason],
      paid_at:
        if(state == :paid, do: DateTime.add(subscription.current_period_end, attempt, :second))
    })
  end

  defp check!(expected, before, renewed, ctx, now) do
    assert renewed.status == expected.status

    for {field, want} <- expected, want != :any do
      check_field!(field, want, before, renewed, ctx, now)
    end

    if renewed.status in [:active, :past_due], do: assert_scheduled!(renewed)
  end

  # The next attempt at its retry time, or the next renewal at the period's end.
  defp assert_scheduled!(renewed) do
    at = renewed.retry_at || renewed.current_period_end
    jobs = all_enqueued(worker: Billing.Workers.Renew, args: %{"subscription_id" => renewed.id})

    assert Enum.any?(jobs, &(abs(DateTime.diff(&1.scheduled_at, at, :millisecond)) < 1_000)),
           "no renewal scheduled at #{at}: #{inspect(Enum.map(jobs, & &1.scheduled_at))}"
  end

  defp check_field!(:status, _want, _before, _renewed, _ctx, _now), do: :ok

  defp check_field!(:attempt, want, _before, renewed, _ctx, _now),
    do: assert(renewed.renewal_attempt == want)

  defp check_field!(:plan, want, _before, renewed, ctx, _now),
    do: assert(renewed.plan_id == ctx.plans[want].id)

  defp check_field!(:url, want, _before, renewed, _ctx, _now),
    do: assert(renewed.action_url == want)

  defp check_field!(:reason, :shown, _before, renewed, _ctx, _now),
    do: assert(is_binary(renewed.failure_reason) and String.trim(renewed.failure_reason) != "")

  defp check_field!(:reason, want, _before, renewed, _ctx, _now),
    do: assert(renewed.failure_reason == want)

  defp check_field!(:period, :same, before, renewed, _ctx, _now) do
    assert renewed.current_period_start == before.current_period_start
    assert renewed.current_period_end == before.current_period_end
  end

  defp check_field!(:period, :next, before, renewed, _ctx, _now) do
    assert renewed.current_period_start == before.current_period_end
    assert DateTime.compare(renewed.current_period_end, before.current_period_end) == :gt
  end

  defp check_field!(:retry_at, nil, _before, renewed, _ctx, _now),
    do: assert(renewed.retry_at == nil)

  defp check_field!(:retry_at, :kept, before, renewed, _ctx, _now),
    do: assert(renewed.retry_at == before.retry_at)

  defp check_field!(:retry_at, :grace_end, before, renewed, _ctx, _now),
    do: assert(renewed.retry_at == DateTime.add(before.current_period_end, @grace, :second))

  defp check_field!(:retry_at, {:after, days}, _before, renewed, _ctx, now) do
    assert renewed.retry_at != nil
    # The action reads the clock a moment after the test does.
    assert DateTime.diff(renewed.retry_at, DateTime.add(now, days * @day, :second)) in 0..60
  end
end
