defmodule Lagrange.Tenancy.TelemetryTest do
  @moduledoc """
  Attribution: every tenant-scoped operation emits a retrievable record naming
  the tenant it acted on, and every scope refusal names its reason (002 T028,
  SC-009, FR-024, Principle VII).
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Events, only: [listen: 1, assert_event: 2]

  alias Lagrange.Scope
  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Telemetry
  alias Lagrange.Platform.TestSupport.Generators

  # The declared list, not an inline literal, so a
  # renamed event cannot silently stop being watched here.
  @events Telemetry.events()

  setup do
    listen(@events)

    %{admin: Generators.Accounts.platform_admin()}
  end

  describe "lifecycle attribution (SC-009, FR-024)" do
    @tag subject: "Lagrange.Tenancy/provisioning-emits-event-naming-tenant"
    test "provisioning emits an event naming the tenant", %{admin: admin} do
      {:ok, tenant} =
        Tenancy.provision_tenant("tel-#{System.unique_integer([:positive])}", actor: admin)

      {_measurements, %{tenant_id: tenant_id}} =
        assert_event([:lagrange, :tenancy, :transitioned], %{event: :provisioned, tenant_id: _})

      assert tenant_id == tenant.id
    end

    @tag subject: "Lagrange.Tenancy/transition-emits-event"
    test "each transition emits its own event", %{admin: admin} do
      tenant = Ash.Generator.generate(Generators.Tenancy.tenant())
      {:ok, tenant} = Tenancy.activate_tenant(tenant, actor: admin)
      assert_event([:lagrange, :tenancy, :transitioned], %{event: :activated})

      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "reason", actor: admin)
      assert_event([:lagrange, :tenancy, :transitioned], %{event: :suspended})

      {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: admin)
      assert_event([:lagrange, :tenancy, :transitioned], %{event: :resumed})

      {:ok, _} = Tenancy.offboard_tenant(tenant, actor: admin)
      assert_event([:lagrange, :tenancy, :transitioned], %{event: :offboarding})
    end
  end

  describe "scope attribution (FR-024)" do
    @tag subject: "Lagrange.Tenancy/building-scope-emits-event-naming"
    test "building a scope emits an event naming the tenant" do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, _scope} = Scope.for_tenant(tenant)

      {_measurements, %{tenant_id: tenant_id}} =
        assert_event([:lagrange, :tenancy, :scope, :built], %{tenant_id: _})

      assert tenant_id == tenant.id
    end

    @tag subject: "Lagrange.Tenancy/refusal-emits-distinct-reason"
    test "each refusal emits its distinct reason", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "reason", actor: admin)

      {:error, :tenant_suspended} = Scope.for_tenant(tenant)

      {_measurements, %{tenant_id: tenant_id}} =
        assert_event([:lagrange, :tenancy, :scope, :refused], %{
          reason: :tenant_suspended,
          tenant_id: _
        })

      assert tenant_id == tenant.id

      unknown = Ash.UUID.generate()
      {:error, :tenant_not_found} = Scope.for_tenant(unknown)

      assert_event([:lagrange, :tenancy, :scope, :refused], %{reason: :tenant_not_found})
    end
  end
end
