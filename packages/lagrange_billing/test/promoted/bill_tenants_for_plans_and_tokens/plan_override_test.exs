Code.require_file("support/billing.exs", __DIR__)

defmodule Lagrange.Promoted.BillTenantsForPlansAndTokens.Billing.PlanOverrideTest do
  @moduledoc """
  `tenancy/FR-010/S1` -- an operator's override survives a subscription
  cancellation, and is still shown.
  `tenancy/FR-010/S2` -- clearing an override with no active subscription
  makes the tenant free.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  setup do
    Support.use_payments()

    %{
      tenant: Generators.Tenancy.active_tenant(),
      plan: Support.plan!(),
      admin: Generators.Accounts.platform_admin()
    }
  end

  describe "tenancy/FR-010/S1" do
    @tag subject: "Lagrange.Tenancy/cancellation-does-not-move-overridden"
    test "a cancellation does not move an overridden plan", %{tenant: t, plan: p, admin: admin} do
      Support.subscribe!(t, p)

      assert {:ok, _} =
               Lagrange.Tenancy.override_tenant_plan(Support.tenant!(t), :pro, "launch partner",
                 actor: admin
               )

      Support.set_status!(t, :canceled)

      tenant = Support.tenant!(t)
      assert tenant.plan == :pro
      assert tenant.plan_override == :pro
      assert tenant.plan_override_reason == "launch partner"
    end

    @tag subject: "Lagrange.Tenancy/override-to-free-wins-over"
    test "an override to free wins over an active subscription", %{tenant: t, plan: p, admin: a} do
      Support.subscribe!(t, p)

      assert {:ok, tenant} =
               Lagrange.Tenancy.override_tenant_plan(Support.tenant!(t), :free, "abuse hold",
                 actor: a
               )

      assert tenant.plan == :free
    end
  end

  describe "tenancy/FR-010/S2" do
    @tag subject: "Lagrange.Tenancy/clearing-with-no-subscription-is"
    test "clearing with no subscription is free", %{tenant: t, admin: admin} do
      {:ok, tenant} = Lagrange.Tenancy.override_tenant_plan(t, :pro, "trial", actor: admin)
      assert tenant.plan == :pro

      assert {:ok, tenant} = Lagrange.Tenancy.clear_tenant_plan_override(tenant, actor: admin)
      assert tenant.plan == :free
      assert tenant.plan_override == nil
    end

    @tag subject: "Lagrange.Tenancy/clearing-with-active-subscription-follows"
    test "clearing with an active subscription follows it", %{tenant: t, plan: p, admin: admin} do
      Support.subscribe!(t, p)

      {:ok, tenant} =
        Lagrange.Tenancy.override_tenant_plan(Support.tenant!(t), :free, "x", actor: admin)

      assert {:ok, tenant} = Lagrange.Tenancy.clear_tenant_plan_override(tenant, actor: admin)
      assert tenant.plan == :pro
    end

    @tag subject: "Lagrange.Tenancy/tenant-cannot-override-its-own"
    test "a tenant cannot override its own plan", %{tenant: t} do
      {:ok, scope} = Lagrange.Scope.for_tenant(t, actor: Generators.Accounts.normal_actor())

      assert {:error, _} = Lagrange.Tenancy.override_tenant_plan(t, :pro, "mine", scope: scope)
    end
  end
end
