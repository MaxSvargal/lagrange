defmodule Lagrange.Platform.TestSupport.KeyedNote do
  @moduledoc "`tenant_notes` under a primary key not named `id`, for the purge's paging (`tenancy/FR-015`)."
  use Ash.Resource,
    domain: Lagrange.Platform.TestSupport.Notes,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("tenant_notes")
    repo(Lagrange.Platform.TestRepo)
  end

  attributes do
    attribute :note_key, :uuid, primary_key?: true, allow_nil?: false, source: :id
    attribute :tenant_id, :uuid, allow_nil?: false
  end

  actions do
    defaults([:read])
  end
end
