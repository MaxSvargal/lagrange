defmodule Lagrange.Tenancy.PolicyTest do
  @moduledoc """
  Lifecycle actions require an explicitly authorized platform-admin actor, and a
  cross-tenant read is reachable only through that admin path — never by ambient
  scope.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- tenant lifecycle is admin-only, and a scope reads only its own tenant

  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Tenant
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    %{admin: Generators.Accounts.platform_admin(), user: Generators.Accounts.normal_actor()}
  end

  describe "lifecycle actions are admin-only (FR-006)" do
    @tag subject: "Lagrange.Tenancy/non-admin-provision"
    test "a non-admin cannot provision", %{user: user} do
      refute Ash.can?({Tenant, :provision, %{name: "nope"}}, user)
    end

    @tag subject: "Lagrange.Tenancy/non-admin-activate-suspend-resume"
    test "a non-admin cannot activate, suspend, resume, or offboard", %{user: user} do
      tenant = Generators.Tenancy.active_tenant()

      refute Ash.can?({tenant, :activate}, user)
      refute Ash.can?({tenant, :suspend, %{reason: "x"}}, user)
      refute Ash.can?({tenant, :resume}, user)
      refute Ash.can?({tenant, :offboard}, user)
      refute Ash.can?({tenant, :finalize_offboarding}, user)
    end

    @tag subject: "Lagrange.Tenancy/non-admin-invoking-lifecycle-action"
    test "a non-admin invoking a lifecycle action is forbidden at runtime", %{user: user} do
      tenant = Generators.Tenancy.active_tenant()

      assert {:error, %Ash.Error.Forbidden{}} =
               Tenancy.suspend_tenant(tenant, "unauthorized", actor: user)
    end

    @tag subject: "Lagrange.Tenancy/admin-drive-whole-lifecycle"
    test "an admin can drive the whole lifecycle", %{admin: admin} do
      assert Ash.can?({Tenant, :provision, %{name: "ok"}}, admin)

      tenant = Generators.Tenancy.active_tenant()
      assert Ash.can?({tenant, :suspend, %{reason: "x"}}, admin)
      assert Ash.can?({tenant, :offboard}, admin)
    end

    @tag subject: "Lagrange.Tenancy/actor-identity-forbidden"
    test "an actor with no identity at all is forbidden" do
      tenant = Generators.Tenancy.active_tenant()

      assert {:error, %Ash.Error.Forbidden{}} =
               Tenancy.suspend_tenant(tenant, "anonymous", actor: nil)
    end
  end

  describe "cross-tenant reads (FR-006)" do
    @tag subject: "Lagrange.Tenancy/tenant-scope-reads-row"
    test "a tenant scope reads only its own row" do
      {tenant_a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {tenant_b, _scope_b} = Generators.Tenancy.tenant_with_scope()

      # The scope's actor is an admin in the fixture, so strip it: this asserts
      # what a *tenant* scope alone can reach.
      scope = %{scope_a | actor: nil}

      {:ok, visible} = Tenancy.list_tenants(scope: scope, authorize?: true)
      ids = Enum.map(visible, & &1.id)

      assert ids == [tenant_a.id]
      refute tenant_b.id in ids
    end

    @tag subject: "Lagrange.Tenancy/admin-path-read-across-tenants"
    test "the admin path can read across tenants", %{admin: admin} do
      {a, _} = Generators.Tenancy.tenant_with_scope()
      {b, _} = Generators.Tenancy.tenant_with_scope()

      {:ok, all} = Tenancy.list_tenants(actor: admin)
      ids = Enum.map(all, & &1.id)

      assert a.id in ids
      assert b.id in ids
    end
  end
end
