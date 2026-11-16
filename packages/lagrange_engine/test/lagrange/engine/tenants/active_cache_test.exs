defmodule Lagrange.Engine.Tenants.ActiveCacheTest do
  @moduledoc """
  `tenancy/FR-018`: the tenant fan-out's active list is read at most once
  per `ttl_ms` per node.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: tenancy/FR-018 -- the fan-out's list is kept, the trigger's own check is not

  alias Lagrange.Engine.Tenants.ActiveCache
  alias Lagrange.Engine.Test.Generators

  # guards: the node's table is shared by every async test; each test keeps its
  # list in a table of its own, so another test's read cannot replace it

  setup do
    %{table: :ets.new(__MODULE__, [:public, :set])}
  end

  @tag subject: "Lagrange.Engine.Tenants.ActiveCache/kept-within-ttl"
  test "a read within the ttl is kept, and one past it reads again", %{table: table} do
    before = ActiveCache.active(ttl_ms: 0, table: table)
    tenant = Generators.Tenancy.active_tenant()

    assert ActiveCache.active(ttl_ms: 60_000, table: table) == before
    refute tenant.id in ActiveCache.active(ttl_ms: 60_000, table: table)
    assert tenant.id in ActiveCache.active(ttl_ms: 0, table: table)
  end

  @tag subject: "Lagrange.Engine.Tenants.ActiveCache/own-table-kept-from-node-reads"
  test "a read of the node's table does not replace a list kept in another", %{table: table} do
    before = ActiveCache.active(ttl_ms: 0, table: table)
    _tenant = Generators.Tenancy.active_tenant()
    _node = ActiveCache.active(ttl_ms: 0)

    assert ActiveCache.active(ttl_ms: 60_000, table: table) == before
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
