# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-bill-tenants-for-plans-and-tokens/contract/plan_override_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/billing.exs", __DIR__)

defmodule Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.PlanOverrideTest do
  @moduledoc """
  `tenancy/FR-010/S1` -- an operator's override survives a subscription
  cancellation, and is still shown.
  `tenancy/FR-010/S2` -- clearing an override with no active subscription
  makes the tenant free.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  setup do
    Support.use_provider(Fake)

    %{
      tenant: Generators.Tenancy.active_tenant(),
      plan: Support.plan!(),
      admin: Generators.Accounts.platform_admin()
    }
  end

  describe "tenancy/FR-010/S1" do
    @tag subject: "Axonn.Tenancy/cancellation-does-not-move-overridden"
    test "a cancellation does not move an overridden plan", %{tenant: t, plan: p, admin: admin} do
      Support.subscribe!(t, p)

      assert {:ok, _} =
               Axonn.Tenancy.override_tenant_plan(Support.tenant!(t), :pro, "launch partner",
                 actor: admin
               )

      assert {:ok, _} = Support.deliver!(t, p, :canceled)

      tenant = Support.tenant!(t)
      assert tenant.plan == :pro
      assert tenant.plan_override == :pro
      assert tenant.plan_override_reason == "launch partner"
    end

    @tag subject: "Axonn.Tenancy/override-to-free-wins-over"
    test "an override to free wins over an active subscription", %{tenant: t, plan: p, admin: a} do
      Support.subscribe!(t, p)

      assert {:ok, tenant} =
               Axonn.Tenancy.override_tenant_plan(Support.tenant!(t), :free, "abuse hold",
                 actor: a
               )

      assert tenant.plan == :free
    end
  end

  describe "tenancy/FR-010/S2" do
    @tag subject: "Axonn.Tenancy/clearing-with-no-subscription-is"
    test "clearing with no subscription is free", %{tenant: t, admin: admin} do
      {:ok, tenant} = Axonn.Tenancy.override_tenant_plan(t, :pro, "trial", actor: admin)
      assert tenant.plan == :pro

      assert {:ok, tenant} = Axonn.Tenancy.clear_tenant_plan_override(tenant, actor: admin)
      assert tenant.plan == :free
      assert tenant.plan_override == nil
    end

    @tag subject: "Axonn.Tenancy/clearing-with-active-subscription-follows"
    test "clearing with an active subscription follows it", %{tenant: t, plan: p, admin: admin} do
      Support.subscribe!(t, p)

      {:ok, tenant} =
        Axonn.Tenancy.override_tenant_plan(Support.tenant!(t), :free, "x", actor: admin)

      assert {:ok, tenant} = Axonn.Tenancy.clear_tenant_plan_override(tenant, actor: admin)
      assert tenant.plan == :pro
    end

    @tag subject: "Axonn.Tenancy/tenant-cannot-override-its-own"
    test "a tenant cannot override its own plan", %{tenant: t} do
      {:ok, scope} = Axonn.Scope.for_tenant(t, actor: Generators.Accounts.normal_actor())

      assert {:error, _} = Axonn.Tenancy.override_tenant_plan(t, :pro, "mine", scope: scope)
    end
  end
end
