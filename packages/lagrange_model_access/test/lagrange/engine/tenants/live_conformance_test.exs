defmodule Lagrange.Engine.Tenants.LiveConformanceTest do
  @moduledoc """
  `Lagrange.Platform.Ports.Tenants` against the tenants conformance suite
  (`verification/FR-037`); it needs only Postgres, so it runs on every push.
  """
  use Lagrange.Platform.DataCase, async: true

  use Lagrange.Ports.Conformance,
    port: :tenants,
    adapter: Lagrange.Platform.Ports.Tenants,
    tier: :every_push

  use Lagrange.Engine.Tenants.Conformance, adapter: Lagrange.Platform.Ports.Tenants

  alias Lagrange.Platform.Ports.Tenants
  alias Lagrange.Platform.TestSupport.Generators

  @tag subject: "Lagrange.Platform.Ports.Tenants/suspended-is-not-active"
  test "a suspended tenant is not active, one tenant's check and the list agree" do
    tenant = Generators.Tenancy.active_tenant()
    assert Tenants.active?(tenant.id)

    {:ok, _tenant} =
      Lagrange.Tenancy.suspend_tenant(tenant, "unpaid",
        actor: Generators.Accounts.platform_admin()
      )

    refute Tenants.active?(tenant.id)
    refute tenant.id in Tenants.active()
  end
end
