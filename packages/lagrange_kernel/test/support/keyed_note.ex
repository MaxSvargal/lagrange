defmodule Lagrange.Platform.TestSupport.KeyedNote do
  @moduledoc "`tenant_notes` under a primary key not named `id`, for the purge's paging (`tenancy/FR-015`)."
  use Ash.Resource,
    domain: Lagrange.Platform.TestSupport.Notes,
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  postgres do
    table("tenant_notes")
    repo(Lagrange.Platform.TestRepo)
  end

  tenant_isolation do
    isolated?(:by_check)
    reason("a test-support view of `tenant_notes`, read only by the purge test")
  end

  tenant_content do
    key(:tenant_id)
    kept("a second view of `tenant_notes`; `TenantNote` declares the table's removal")
  end

  attributes do
    attribute :note_key, :uuid, primary_key?: true, allow_nil?: false, source: :id
    attribute :tenant_id, :uuid, allow_nil?: false
  end

  actions do
    defaults([:read])
  end
end
