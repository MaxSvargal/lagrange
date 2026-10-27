Code.require_file("support/billing.exs", __DIR__)

defmodule Lagrange.Promoted.BillTenantsForPlansAndTokens.Billing.SubscriptionWritesTest do
  @moduledoc """
  `billing/FR-006/S1` -- past due keeps paid terms; only the cancellation
  takes them away.
  The subscription's writes are the platform's own; none is an operator's or
  a tenant's to call.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  setup do
    Support.use_payments()
    %{tenant: Generators.Tenancy.active_tenant(), plan: Support.plan!()}
  end

  @tag subject: "Lagrange.Billing.Subscription/subscription-has-no-write-operator"
  test "the subscription has no write an operator or tenant could call" do
    writes =
      for action <- Ash.Resource.Info.actions(Lagrange.Billing.Subscription),
          action.type in [:create, :update, :destroy],
          do: action.name

    assert writes == [:start, :renew, :change_plan, :cancel, :convert]
  end

  describe "billing/FR-006/S1" do
    @tag subject: "Lagrange.Billing/past-due-stays-paid-cancellation"
    test "past due stays paid; the cancellation makes it free", %{tenant: t, plan: p} do
      Support.subscribe!(t, p)
      assert Support.tenant!(t).plan == :pro

      assert Support.set_status!(t, :past_due).status == :past_due
      assert Support.tenant!(t).plan == :pro

      Support.set_status!(t, :canceled)
      assert Support.tenant!(t).plan == :free
    end
  end
end
