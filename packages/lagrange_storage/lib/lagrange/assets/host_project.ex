defmodule Lagrange.Assets.Host do
  @moduledoc "The host rows an asset's foreign key points at (`platform/FR-012`)."
  @moduledoc tier: :internal
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Lagrange.Assets.HostProject
  end
end

defmodule Lagrange.Assets.HostProject do
  @moduledoc """
  A host project as an asset's foreign key sees it, on the table
  `Lagrange.Assets.Asset.project_table/0` names. The host's own resource owns,
  migrates and serves that table; a read here is refused.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Assets.Host,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess]

  postgres do
    table Lagrange.Assets.Asset.project_table()
    migrate? false
  end

  policies do
    policy action_type(:read) do
      forbid_if(always())
    end
  end

  attributes do
    uuid_v7_primary_key :id
    attribute :owner_ref, :string, public?: true, allow_nil?: false
    attribute :name, :string, public?: true, allow_nil?: false
  end

  actions do
    read :read do
      primary? true
      description "Refused: the host's own resource reads its projects."

      pagination keyset?: true,
                 offset?: true,
                 countable: true,
                 max_page_size: 250,
                 required?: false
    end
  end
end
