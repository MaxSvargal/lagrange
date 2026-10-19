# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-bill-tenants-for-plans-and-tokens/contract/subscription_mirror_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/billing.exs", __DIR__)

defmodule Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.SubscriptionMirrorTest do
  @moduledoc """
  `billing/FR-003/S1` -- an operator's plan change is a request to the
  provider; the mirrored plan moves only when the provider's confirmation is
  applied.
  `billing/FR-006/S1` -- past due keeps paid terms; only the provider's
  cancellation takes them away.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  setup do
    Support.use_provider(Fake)
    %{tenant: Generators.Tenancy.active_tenant(), plan: Support.plan!()}
  end

  describe "billing/FR-003/S1" do
    @tag subject: "Axonn.Billing/provider-is-asked-and-mirror"
    test "the provider is asked, and the mirror waits for its event", %{tenant: t, plan: p} do
      subscription = Support.subscribe!(t, p)
      bigger = Support.plan!("scale", 50_000)

      assert :ok =
               Axonn.Billing.request_plan_change(subscription, bigger, "customer asked",
                 actor: Generators.Accounts.platform_admin()
               )

      Axonn.Resource.Effects.Testing.run_effects()
      assert [{:change_plan, [ref, refs, _key]}] = Fake.calls(:change_plan)
      assert ref == subscription.subscription_ref
      assert refs == bigger.provider_refs["fake"]

      assert Support.subscription!(t).plan_id == p.id

      assert {:ok, _} = Support.deliver!(t, bigger, :active)
      assert Support.subscription!(t).plan_id == bigger.id
    end

    @tag subject: "Axonn.Billing.Subscription/subscription-has-no-write-operator"
    test "the subscription has no write an operator or tenant could call" do
      writes =
        for action <- Ash.Resource.Info.actions(Axonn.Billing.Subscription),
            action.type in [:create, :update, :destroy],
            do: action.name

      assert writes == [:apply_provider_state, :reconcile]
    end
  end

  describe "billing/FR-006/S1" do
    @tag subject: "Axonn.Billing/past-due-stays-paid-cancellation"
    test "past due stays paid; the cancellation makes it free", %{tenant: t, plan: p} do
      Support.subscribe!(t, p)
      assert Support.tenant!(t).plan == :pro

      assert {:ok, _} = Support.deliver!(t, p, :past_due)
      assert Support.subscription!(t).status == :past_due
      assert Support.tenant!(t).plan == :pro

      assert {:ok, _} = Support.deliver!(t, p, :canceled)
      assert Support.tenant!(t).plan == :free
    end
  end
end
