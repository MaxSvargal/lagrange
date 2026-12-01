defmodule Lagrange.Billing.RenewalUnscheduledTest do
  @moduledoc """
  A renewal whose next renewal cannot be scheduled fails with that cause and leaves the
  subscription as it was (`billing/FR-006/S1`: while the subscription lives, its next attempt or
  renewal is scheduled). The job store refuses to move the subscription's waiting job, which is
  how `Oban.insert/1` answers an error without aborting the transaction.
  """
  # guards: billing/FR-006
  # Sync: shared_sandbox -- the trigger on oban_jobs locks the job table for every test until the sandbox rolls back.
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Billing
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangePayments.Renewal

  @hour 3_600
  @day 86_400

  setup do
    with_config(:lagrange_billing, [{Billing.Payments, provider: LagrangePayments.Providers.Fake}])

    %{tenant: Generators.Tenancy.active_tenant()}
  end

  @tag subject: "Lagrange.Billing.Changes.Renew.change/3/unscheduled"
  test "a paid renewal whose next renewal cannot be scheduled fails and keeps the period", ctx do
    now = DateTime.utc_now()
    plan = plan!()
    subscription = subscribe!(ctx, plan, DateTime.add(now, -@hour, :second))
    paid!(ctx, subscription)

    {:ok, _waiting} = Billing.Workers.Renew.schedule(subscription.id, DateTime.add(now, @day))
    refuse_job_moves!()

    assert {:error, error} =
             subscription
             |> Ash.Changeset.for_update(:renew, %{}, authorize?: false)
             |> Ash.update()

    assert Exception.message(error) =~ "Ecto.StaleEntryError"

    kept = Ash.get!(Billing.Subscription, subscription.id, authorize?: false)
    assert kept.status == :active
    assert kept.current_period_start == subscription.current_period_start
    assert kept.current_period_end == subscription.current_period_end
  end

  defp refuse_job_moves! do
    TestRepo.query!("""
    CREATE FUNCTION keep_renewal_job() RETURNS trigger LANGUAGE plpgsql AS
    $$ BEGIN RETURN NULL; END $$
    """)

    TestRepo.query!("""
    CREATE TRIGGER keep_renewal_job BEFORE UPDATE ON oban_jobs FOR EACH ROW
    WHEN (OLD.worker = 'Lagrange.Billing.Workers.Renew') EXECUTE FUNCTION keep_renewal_job()
    """)
  end

  defp plan! do
    Billing.seed_plan!(
      %{
        key: "pro-#{System.unique_integer([:positive])}",
        tier: :pro,
        prices: %{"USD" => 2_500},
        included_tokens: 1_000
      },
      authorize?: false
    )
  end

  defp subscribe!(ctx, plan, period_end) do
    Ash.Seed.seed!(Billing.Subscription, %{
      tenant_id: ctx.tenant.id,
      provider: "contract",
      subscription_ref: "sub-#{System.unique_integer([:positive])}",
      method_ref: "method-saved",
      status: :active,
      plan_id: plan.id,
      currency: "USD",
      renewal_attempt: 1,
      current_period_start: DateTime.add(period_end, -30 * @day, :second),
      current_period_end: period_end
    })
  end

  defp paid!(ctx, subscription) do
    period_start = subscription.current_period_end

    Ash.Seed.seed!(Billing.SubscriptionCharge, %{
      tenant_id: ctx.tenant.id,
      subscription_id: subscription.id,
      kind: :renewal,
      plan_id: subscription.plan_id,
      key: Renewal.key(subscription.id, period_start, 1),
      period_start: period_start,
      attempt: 1,
      amount: 2_500,
      currency: "USD",
      provider: "contract",
      state: :paid,
      paid_at: DateTime.add(period_start, 1, :second)
    })
  end
end
