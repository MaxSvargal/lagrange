defmodule Lagrange.Resource.Preparations.SetTenantSetting do
  @moduledoc """
  Sets a read's tenant for row-level security when the read runs inside a
  transaction, and warns when it does not while the switch is on
  (`platform/FR-078`). Added by `Lagrange.Resource.Transformers.RowLevelSecurity`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  alias Lagrange.Resource.RowLevelSecurity

  @impl true
  def prepare(query, _opts, _context) do
    tenant = query.to_tenant || query.tenant || query.context[:tenant_id]
    repo = AshPostgres.DataLayer.Info.repo(query.resource, :read)

    cond do
      is_nil(tenant) -> :ok
      repo.in_transaction?() -> RowLevelSecurity.put(query.resource, tenant)
      true -> RowLevelSecurity.outside_transaction(query.resource)
    end

    query
  end
end
