defmodule Lagrange.Storage.TenantLifecycle do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @moduledoc """
  Storage's part of a tenant's lifecycle (`platform/FR-013`): a purged
  tenant's stored objects, then its workspace, are removed
  (`tenancy/FR-015`).
  """
  @behaviour Lagrange.Tenancy.Lifecycle

  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Objects

  @impl true
  def purge(tenant_id) do
    with :ok <- Objects.delete_prefix(tenant_id), do: Filesystem.remove_tenant(tenant_id)
  end
end
