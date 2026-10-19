Code.require_file(
  "../bill_tenants_for_plans_and_tokens/support/billing.exs",
  __DIR__
)

defmodule Axonn.Promoted.ProviderEventsSettleNewest.ProviderTieTest do
  @moduledoc """
  Promoted out of the archived change provider-events-settle-newest.

  `billing/FR-013/S1` -- a payment that arrives as two events of one second ends active.
  `billing/FR-013/S2` -- a cancellation that ties with an earlier event is not lost.
  `billing/FR-013/S3` -- an older event neither changes the mirror nor reaches the provider.
  `billing/FR-013/S4` -- an unreadable provider leaves the event for a retry.
  `billing/FR-013/S5` -- a repeated state of one second changes nothing.
  """
  # Sync: binds the node-global billing provider config and the Fake's recording.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  @at ~U[2026-09-01 00:00:00.000000Z]

  setup do
    Support.use_provider(Fake)
    %{tenant: Generators.Tenancy.active_tenant(), plan: Support.plan!()}
  end

  defp current_state(tenant, plan, status),
    do: Support.subscription_event(tenant, plan, status).subscription

  defp ok_answer(tenant, plan, status), do: {:ok, current_state(tenant, plan, status)}

  defp drain_retries,
    do: Oban.drain_queue(queue: :billing_events, with_recursion: true, with_scheduled: true)

  describe "billing/FR-013/S1" do
    @tag subject: "Axonn.Billing/incomplete-then-active-of-same"
    test "incomplete then active of the same second ends active", %{tenant: t, plan: p} do
      Fake.script(:fetch_subscription, [ok_answer(t, p, :active)])

      assert {:ok, _} = Support.deliver!(t, p, :incomplete, occurred_at: @at)
      assert {:ok, _} = Support.deliver!(t, p, :active, occurred_at: @at)

      assert Support.subscription!(t).status == :active
      assert Support.tenant!(t).plan == :pro
    end

    @tag subject: "Axonn.Billing/active-then-incomplete-ends-active"
    test "active then incomplete ends active as well", %{tenant: t, plan: p} do
      Fake.script(:fetch_subscription, [ok_answer(t, p, :active)])

      assert {:ok, _} = Support.deliver!(t, p, :active, occurred_at: @at)
      assert {:ok, _} = Support.deliver!(t, p, :incomplete, occurred_at: @at)

      assert Support.subscription!(t).status == :active
      assert Support.tenant!(t).plan == :pro
    end
  end

  describe "billing/FR-013/S2" do
    @tag subject: "Axonn.Billing/canceled-after-active-of-same"
    test "canceled after active of the same second ends canceled", %{tenant: t, plan: p} do
      Fake.script(:fetch_subscription, [ok_answer(t, p, :canceled)])

      assert {:ok, _} = Support.deliver!(t, p, :active, occurred_at: @at)
      assert Support.tenant!(t).plan == :pro
      assert {:ok, _} = Support.deliver!(t, p, :canceled, occurred_at: @at)

      assert Support.subscription!(t).status == :canceled
      assert Support.tenant!(t).plan == :free
    end
  end

  describe "billing/FR-013/S3" do
    @tag subject: "Axonn.Billing/event-older-than-applied-state"
    test "an event older than the applied state is ignored without a read", %{tenant: t, plan: p} do
      assert {:ok, _} = Support.deliver!(t, p, :active, occurred_at: @at)

      assert {:ok, _} =
               Support.deliver!(t, p, :incomplete, occurred_at: DateTime.add(@at, -1, :second))

      subscription = Support.subscription!(t)
      assert subscription.status == :active
      assert DateTime.compare(subscription.provider_updated_at, @at) == :eq
      assert Fake.calls(:fetch_subscription) == []
    end
  end

  describe "billing/FR-013/S4" do
    @tag subject: "Axonn.Billing.ProviderEvent/failed-read-fails-event-and"
    test "a failed read fails the event and the retry settles it", %{tenant: t, plan: p} do
      Fake.script(:fetch_subscription, [{:error, :unavailable}, ok_answer(t, p, :active)])

      assert {:ok, _} = Support.deliver!(t, p, :incomplete, occurred_at: @at)
      assert {:ok, _} = Support.deliver!(t, p, :active, occurred_at: @at, ref: "evt_tied")
      [tied] = Enum.filter(Support.provider_events(), &(&1.event_ref == "evt_tied"))

      failed = Ash.get!(Axonn.Billing.ProviderEvent, tied.id, authorize?: false)
      assert failed.outcome == :failed
      assert Support.subscription!(t).status == :incomplete
      assert Support.tenant!(t).plan == :free

      drain_retries()

      settled = Ash.get!(Axonn.Billing.ProviderEvent, tied.id, authorize?: false)
      assert settled.outcome == :processed
      assert Support.subscription!(t).status == :active
      assert Support.tenant!(t).plan == :pro
      assert length(Fake.calls(:fetch_subscription)) == 2
    end
  end

  describe "billing/FR-013/S5" do
    @tag subject: "Axonn.Billing/applied-state-repeated-in-same"
    test "the applied state repeated in the same second reads nothing", %{tenant: t, plan: p} do
      period = [occurred_at: @at, period_start: DateTime.add(@at, -1, :day)]
      assert {:ok, _} = Support.deliver!(t, p, :active, period)
      before = Support.subscription!(t)

      assert {:ok, _} = Support.deliver!(t, p, :active, period)

      assert Support.subscription!(t) == before
      assert Fake.calls(:fetch_subscription) == []
    end
  end
end
