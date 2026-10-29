defmodule Lagrange.Tenancy.Changes.SetRowTenant do
  @moduledoc """
  Sets an export record's own `tenant_id` as its write's row-level security
  tenant (`platform/FR-078`): the export writes its records with no tenant
  scope, through the platform repo.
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
  def atomic(changeset, _opts, _context),
    do: RowLevelSecurity.put_atomic(changeset, tenant(changeset))

  defp tenant(changeset),
    do: Ash.Changeset.get_attribute(changeset, :tenant_id) || changeset.data.tenant_id
end
