defmodule Lagrange.Resource.Changes.SetTenantSetting do
  @moduledoc """
  Records the action's tenant for its transaction's row-level security
  setting (`platform/FR-078`). Added to every tenant resource by
  `Lagrange.Resource.Transformers.RowLevelSecurity`; atomic, so it adds no hook.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Resource.RowLevelSecurity

  @impl true
  def change(changeset, _opts, _context) do
    RowLevelSecurity.put(changeset.resource, tenant(changeset))
    changeset
  end

  @impl true
  def atomic(changeset, _opts, _context) do
    RowLevelSecurity.put(changeset.resource, tenant(changeset))
    :ok
  end

  defp tenant(changeset),
    do: changeset.to_tenant || changeset.tenant || changeset.context[:tenant_id]
end
