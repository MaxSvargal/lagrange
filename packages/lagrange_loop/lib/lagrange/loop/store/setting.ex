defmodule Lagrange.Loop.Store.Setting do
  @moduledoc "A machine-wide setting of the loop, such as the limit of turns at once (`coding-loop/FR-012`)."
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("settings")
    repo(Lagrange.Loop.Repo)
  end

  actions do
    read :read do
      description("Reads the settings.")
      primary?(true)
    end

    destroy :destroy do
      description("Unsets a key.")
      primary?(true)
    end

    create :put do
      description("Sets a key, replacing its value.")
      accept([:key, :value])
      upsert?(true)
      upsert_fields([:value])
    end
  end

  attributes do
    attribute(:key, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:value, :string, public?: true)
  end
end
