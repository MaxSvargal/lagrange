defmodule Lagrange.Tenancy.LifecycleTest do
  @moduledoc """
  The lifecycle gate: exactly one state yields a usable scope, and the four
  refusals are **distinguishable** from one another (002 T025, SC-015, FR-005b,
  FR-026). A caller must be able to tell "no such tenant" from "suspended", so a
  generic error would fail this test even though it also refuses access.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Scope
  alias Lagrange.Tenancy
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    %{admin: Generators.Accounts.platform_admin()}
  end

  describe "which states yield a scope (SC-015, FR-005b)" do
    @tag subject: "Lagrange.Tenancy/active-tenant-yields-scope"
    test "an active tenant yields a scope" do
      tenant = Generators.Tenancy.active_tenant()
      assert {:ok, %Scope{}} = Scope.for_tenant(tenant)
    end

    @tag subject: "Lagrange.Tenancy/provisioning-tenant-refused-tenant-provisioning"
    test "a provisioning tenant is refused with :tenant_provisioning" do
      tenant = Ash.Generator.generate(Generators.Tenancy.tenant())
      assert tenant.state == :provisioning
      assert {:error, :tenant_provisioning} = Scope.for_tenant(tenant)
    end

    @tag subject: [
           "Lagrange.Tenancy/suspended-tenant-refused-tenant-suspended",
           "Lagrange.Tenancy/new-scope-built-suspended-tenant"
         ]
    test "a suspended tenant is refused with :tenant_suspended", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "non-payment", actor: admin)

      assert {:error, :tenant_suspended} = Scope.for_tenant(tenant)
    end

    @tag subject: "Lagrange.Tenancy/offboarding-tenant-refused-tenant-offboarding"
    test "an offboarding tenant is refused with :tenant_offboarding", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)

      assert {:error, :tenant_offboarding} = Scope.for_tenant(tenant)
    end

    @tag subject: "Lagrange.Tenancy/unknown-id-refused-tenant-found"
    test "an unknown id is refused with :tenant_not_found" do
      assert {:error, :tenant_not_found} = Scope.for_tenant(Ash.UUID.generate())
    end

    @tag subject: "Lagrange.Tenancy/five-outcomes-exactly-one-success"
    test "the five outcomes are exactly one success and four distinct errors" do
      admin = Generators.Accounts.platform_admin()

      active = Generators.Tenancy.active_tenant()
      provisioning = Ash.Generator.generate(Generators.Tenancy.tenant())

      suspended = Generators.Tenancy.active_tenant()
      {:ok, suspended} = Tenancy.suspend_tenant(suspended, "reason", actor: admin)

      offboarding = Generators.Tenancy.active_tenant()
      {:ok, offboarding} = Tenancy.offboard_tenant(offboarding, actor: admin)

      outcomes =
        Enum.map(
          [active, provisioning, suspended, offboarding, Ash.UUID.generate()],
          fn subject ->
            case Scope.for_tenant(subject) do
              {:ok, _} -> :ok
              {:error, reason} -> reason
            end
          end
        )

      assert :ok in outcomes
      errors = Enum.reject(outcomes, &(&1 == :ok))

      assert length(errors) == 4
      # Distinguishable: four refusals, four different values.
      assert length(Enum.uniq(errors)) == 4
    end
  end

  describe "state is not directly writable (FR-005a)" do
    @tag subject: "Lagrange.Tenancy/resume-returns-suspended-tenant-service"
    test "resume returns a suspended tenant to service", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "billing", actor: admin)
      {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: admin)

      assert tenant.state == :active
      assert is_nil(tenant.suspended_reason)
      assert {:ok, %Scope{}} = Scope.for_tenant(tenant)
    end

    @tag subject: "Lagrange.Tenancy/illegal-transition-refused"
    test "an illegal transition is refused", %{admin: admin} do
      # provisioning -> suspended is not in the state machine.
      tenant = Ash.Generator.generate(Generators.Tenancy.tenant())

      assert {:error, _} = Tenancy.suspend_tenant(tenant, "too early", actor: admin)
    end

    @tag subject: "Lagrange.Tenancy/transition-stamps-state-changed"
    test "every transition stamps state_changed_at", %{admin: admin} do
      tenant = Ash.Generator.generate(Generators.Tenancy.tenant())
      provisioned_at = tenant.state_changed_at
      assert provisioned_at

      {:ok, activated} = Tenancy.activate_tenant(tenant, actor: admin)
      assert DateTime.compare(activated.state_changed_at, provisioned_at) in [:gt, :eq]

      {:ok, suspended} = Tenancy.suspend_tenant(activated, "reason", actor: admin)

      assert DateTime.compare(suspended.state_changed_at, activated.state_changed_at) in [
               :gt,
               :eq
             ]

      assert suspended.suspended_reason == "reason"
    end
  end
end
