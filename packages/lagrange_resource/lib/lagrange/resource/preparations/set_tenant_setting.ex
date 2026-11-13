defmodule Lagrange.Resource.Preparations.SetTenantSetting do
  @moduledoc """
  Sets a read's tenant for row-level security (`platform/FR-078`): inside a
  transaction at once, and outside one, while the switch is on, by routing the
  read through its platform repo's `TenantReads` (`platform/FR-249`). A read
  on a repo without one is warned about. Added by
  `Lagrange.Resource.Transformers.RowLevelSecurity`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  alias Lagrange.Resource.RowLevelSecurity

  @impl true
  def prepare(query, _opts, _context) do
    tenant = query.to_tenant || query.tenant || query.context[:tenant_id]
    repo = AshPostgres.DataLayer.Info.repo(query.resource, :read)

    cond do
      is_nil(tenant) ->
        query

      repo.in_transaction?() ->
        RowLevelSecurity.put(query.resource, tenant)
        query

      not RowLevelSecurity.enabled?() or query.context[:data_layer][:repo] ->
        query

      function_exported?(repo, :__tenant_reads__, 0) ->
        Ash.Query.set_context(query, %{
          data_layer: %{repo: repo.__tenant_reads__(), tenant: tenant}
        })

      true ->
        RowLevelSecurity.outside_transaction(query.resource)
        query
    end
  end
end
