defmodule Axonn.Engine.Tenants.ActiveCacheTest do
  @moduledoc """
  `tenancy/FR-018`: the tenant fan-out's active list is read at most once
  per `ttl_ms` per node.
  """
  # Sync: node_global -- the table is node-wide, and another test's read would refresh it.
  use Axonn.Engine.Test.DataCase, async: false
  # guards: tenancy/FR-018 -- the fan-out's list is kept, the trigger's own check is not

  alias Axonn.Engine.Tenants.ActiveCache
  alias Axonn.Engine.Test.Generators

  @tag subject: "Axonn.Engine.Tenants.ActiveCache/kept-within-ttl"
  test "a read within the ttl is kept, and one past it reads again" do
    before = ActiveCache.active(ttl_ms: 0)
    tenant = Generators.Tenancy.active_tenant()

    assert ActiveCache.active(ttl_ms: 60_000) == before
    refute tenant.id in ActiveCache.active(ttl_ms: 60_000)
    assert tenant.id in ActiveCache.active(ttl_ms: 0)
  end

  @tag subject: "Axonn.Engine.Tenants/active-one-tenant"
  test "one tenant's check reads that tenant, not the list" do
    tenant = Generators.Tenancy.active_tenant()
    _kept = ActiveCache.active(ttl_ms: 0)
    other = Generators.Tenancy.active_tenant()

    assert Axonn.Engine.Tenants.active?(tenant.id)
    assert Axonn.Engine.Tenants.active?(other.id)
    refute Axonn.Engine.Tenants.active?(Ash.UUIDv7.generate())
  end
end
