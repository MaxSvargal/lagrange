Code.require_file(
  "../bill_tenants_for_plans_and_tokens/support/billing.exs",
  __DIR__
)

defmodule Axonn.Promoted.OffboardingCompletesAndStopsBilling.OffboardingBillingTest do
  @moduledoc """
  Promoted out of the archived change offboarding-completes-and-stops-billing.

  `tenancy/FR-014/S1` -- offboarding asks the provider to cancel.
  `tenancy/FR-014/S2` -- an unreachable provider does not stop offboarding.
  `tenancy/FR-014/S3` -- finalizing waits for the provider.
  `tenancy/FR-014/S4` -- finalizing completes once the provider confirms.
  `tenancy/FR-014/S5` -- an organization without a subscription finalizes as before.
  `billing/FR-017/S1` -- an event for a finalized organization is ignored.
  """
  # Sync: binds the node-global billing provider config and the Fake's recording.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support
  alias Axonn.Tenancy
  alias Axonn.Platform.TestSupport.Generators

  setup do
    Support.use_provider(Fake)
    %{plan: Support.plan!(), admin: Generators.Accounts.platform_admin()}
  end

  defp drain, do: Oban.drain_queue(queue: :billing_events, with_scheduled: true)

  defp cancels, do: Fake.calls(:cancel)

  defp subscription_rows(tenant) do
    Axonn.Billing.Subscription
    |> Ash.Query.filter(tenant_id == ^tenant.id)
    |> Ash.read!(authorize?: false)
  end

  describe "tenancy/FR-014/S1" do
    @tag subject: "Axonn.Tenancy/offboarding-asks-provider-to-cancel"
    @tag given: [:tenant]
    test "offboarding asks the provider to cancel, once, with a fixed key",
         %{tenant: tenant} = ctx do
      %{plan: plan, admin: admin} = ctx
      subscription = Support.subscribe!(tenant, plan)

      assert {:ok, offboarding} = Tenancy.offboard_tenant(tenant, actor: admin)
      assert offboarding.state == :offboarding

      drain()
      drain()

      assert [{:cancel, [ref, key]}] = cancels()
      assert ref == subscription.subscription_ref
      assert key == "offboard-" <> subscription.id
    end
  end

  describe "tenancy/FR-014/S2" do
    @tag subject: "Axonn.Billing/provider-error-leaves-organization-offboarding"
    @tag given: [:tenant]
    test "a provider error leaves the organization offboarding and is retried",
         %{tenant: tenant} = ctx do
      %{plan: plan, admin: admin} = ctx
      Support.subscribe!(tenant, plan)

      Fake.script(:cancel, [{:error, :provider_down}])
      assert {:ok, offboarding} = Tenancy.offboard_tenant(tenant, actor: admin)
      assert offboarding.state == :offboarding

      drain()
      assert [_attempt] = cancels()

      Fake.script(:cancel, [:ok])
      drain()

      assert length(cancels()) == 2
      assert [{:cancel, [_, key1]}, {:cancel, [_, key2]}] = cancels()
      assert key1 == key2
    end
  end

  describe "tenancy/FR-014/S3" do
    @tag subject: "Axonn.Tenancy/finalizing-is-refused-while-subscription"
    @tag given: [:tenant]
    test "finalizing is refused while the subscription is not canceled, and changes nothing",
         %{tenant: tenant} = ctx do
      %{plan: plan, admin: admin} = ctx
      subscription = Support.subscribe!(tenant, plan)
      spend = consumption!(tenant)
      {:ok, offboarding} = Tenancy.offboard_tenant(tenant, actor: admin)

      assert {:error, error} = Tenancy.finalize_offboarding(offboarding, actor: admin)
      message = Exception.message(error)
      assert message =~ subscription.subscription_ref
      assert message =~ "active"
      assert message =~ ~r/cancellation was requested/i

      assert {:ok, still} = Tenancy.get_tenant(tenant.id, actor: admin)
      assert still.state == :offboarding

      assert Ash.get!(Axonn.Metering.ConsumptionRecord, spend.id, authorize?: false).tenant_ref ==
               tenant.id
    end
  end

  describe "tenancy/FR-014/S4" do
    @tag subject: "Axonn.Tenancy/finalizing-completes-once-cancellation-is"
    @tag given: [:tenant]
    test "finalizing completes once the cancellation is applied; the row outlives the tenant",
         %{tenant: tenant} = ctx do
      %{plan: plan, admin: admin} = ctx
      Support.subscribe!(tenant, plan)
      spend = consumption!(tenant)
      {:ok, offboarding} = Tenancy.offboard_tenant(tenant, actor: admin)

      assert {:error, _} = Tenancy.finalize_offboarding(offboarding, actor: admin)

      assert {:ok, _} = Support.deliver!(tenant, plan, :canceled)

      assert :ok = Tenancy.finalize_offboarding(offboarding, actor: admin)
      assert {:error, _} = Tenancy.get_tenant(tenant.id, actor: admin)

      assert [%{status: :canceled}] = subscription_rows(tenant)

      record = Ash.get!(Axonn.Metering.ConsumptionRecord, spend.id, authorize?: false)
      assert record.tenant_deidentified
      refute record.tenant_ref == tenant.id
    end
  end

  describe "tenancy/FR-014/S5" do
    @tag subject: "Axonn.Tenancy/organization-that-never-subscribed-finalizes"
    @tag given: [:tenant]
    test "an organization that never subscribed finalizes with no provider request",
         %{tenant: tenant} = ctx do
      %{admin: admin} = ctx
      {:ok, offboarding} = Tenancy.offboard_tenant(tenant, actor: admin)

      drain()
      assert :ok = Tenancy.finalize_offboarding(offboarding, actor: admin)

      assert {:error, _} = Tenancy.get_tenant(tenant.id, actor: admin)
      assert cancels() == []
    end
  end

  describe "billing/FR-017/S1" do
    @tag subject: "Axonn.Billing/event-after-finalizing-is-stored"
    @tag given: [:tenant]
    test "an event after finalizing is stored, ignored, and changes nothing",
         %{tenant: tenant} = ctx do
      %{plan: plan, admin: admin} = ctx
      Support.subscribe!(tenant, plan)
      late = Support.subscription_event(tenant, plan, :active)
      {:ok, offboarding} = Tenancy.offboard_tenant(tenant, actor: admin)
      assert {:ok, _} = Support.deliver!(tenant, plan, :canceled)
      assert :ok = Tenancy.finalize_offboarding(offboarding, actor: admin)

      before = subscription_rows(tenant)

      {body, headers} = Fake.webhook([late])
      assert {:ok, _} = Axonn.Billing.Webhook.deliver("fake", body, headers)
      Support.drain()

      event =
        Axonn.Billing.ProviderEvent
        |> Ash.Query.filter(event_ref == ^late.ref)
        |> Ash.read_one!(authorize?: false)

      assert event.outcome == :ignored
      assert event.tenant_id == tenant.id
      assert subscription_rows(tenant) == before
    end
  end

  defp consumption!(tenant) do
    Axonn.Metering.record_consumption!(
      %{
        tenant_ref: tenant.id,
        source: "offboarding-#{System.unique_integer([:positive])}",
        source_event_id: "evt-#{System.unique_integer([:positive])}",
        key_origin: :backend_reported,
        unit: :requests,
        backend_kind: :delegated_cli,
        funding_source: :platform_supplied,
        measurement: :self_reported,
        quantity: Decimal.new(1000),
        amount: Decimal.new("1.00"),
        currency: "USD",
        period_start: ~U[2026-05-01 00:00:00.000000Z],
        period_end: ~U[2026-06-01 00:00:00.000000Z],
        occurred_at: ~U[2026-05-15 00:00:00.000000Z]
      },
      authorize?: false
    )
  end
end
