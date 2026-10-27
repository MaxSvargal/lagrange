defmodule Lagrange.Engine.Tenants.ActiveCacheTest do
  @moduledoc """
  `tenancy/FR-018`: the tenant fan-out's active list is read at most once
  per `ttl_ms` per node.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: tenancy/FR-018 -- the fan-out's list is kept, the trigger's own check is not

  alias Lagrange.Engine.Tenants.ActiveCache
  alias Lagrange.Engine.Test.Generators

  @tag subject: "Lagrange.Engine.Tenants.ActiveCache/kept-within-ttl"
  test "a read within the ttl is kept, and one past it reads again" do
    before = ActiveCache.active(ttl_ms: 0)
    tenant = Generators.Tenancy.active_tenant()

    assert ActiveCache.active(ttl_ms: 60_000) == before
    refute tenant.id in ActiveCache.active(ttl_ms: 60_000)
    assert tenant.id in ActiveCache.active(ttl_ms: 0)
  end

  @tag subject: "Lagrange.Engine.Tenants/active-one-tenant"
  test "one tenant's check reads that tenant, not the list" do
    tenant = Generators.Tenancy.active_tenant()
    _kept = ActiveCache.active(ttl_ms: 0)
    other = Generators.Tenancy.active_tenant()

    assert Lagrange.Engine.Tenants.active?(tenant.id)
    assert Lagrange.Engine.Tenants.active?(other.id)
    refute Lagrange.Engine.Tenants.active?(Ash.UUIDv7.generate())
  end
end
