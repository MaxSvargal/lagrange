defmodule Lagrange.Engine.Host do
  @moduledoc "The host rows the engine's relationships point at (`engine/FR-450`)."
  @moduledoc tier: :internal
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Engine.HostProject)
    resource(Lagrange.Engine.HostConsumption)
  end
end

defmodule Lagrange.Engine.HostProject do
  @moduledoc """
  A host project as the engine's foreign keys see it, on the table
  `Lagrange.Engine.Workspace.project_table/0` names. The host's own resource owns,
  migrates and serves that table; a read here is refused.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Engine.Host,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess]

  postgres do
    table(Lagrange.Engine.Workspace.project_table())
    migrate?(false)
  end

  policies do
    policy action_type(:read) do
      forbid_if(always())
    end
  end

  attributes do
    uuid_v7_primary_key(:id)
    attribute(:owner_ref, :string, public?: true, allow_nil?: false)
    attribute(:name, :string, public?: true, allow_nil?: false)
  end

  actions do
    read :read do
      primary?(true)
      description("Refused: the host's own resource reads its projects.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end
  end
end

defmodule Lagrange.Engine.HostConsumption do
  @moduledoc """
  A host consumption row as a run's `:consumption` reads it, on the table
  `Lagrange.Engine.Meter.consumption_table/0` names, under the host's read rule:
  a tenant reads only its own rows.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Engine.Host,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess]

  postgres do
    table(Lagrange.Engine.Meter.consumption_table())
    migrate?(false)
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_ref == ^context(:tenant_id)))
    end
  end

  attributes do
    uuid_v7_primary_key(:id)
    attribute(:tenant_ref, :string, public?: true)
    attribute(:run_ref, :string, public?: true)
    attribute(:model_ref, :string, public?: true)

    attribute(:unit, :atom,
      public?: true,
      constraints: [
        one_of: [
          :input_tokens,
          :output_tokens,
          :cached_input_tokens,
          :cache_creation_tokens,
          :reasoning_tokens,
          :image_output_tokens,
          :requests,
          :embedding_tokens
        ]
      ]
    )

    attribute(:quantity, :decimal, public?: true)
    attribute(:amount, :decimal, public?: true)
    attribute(:occurred_at, :utc_datetime_usec, public?: true)
  end

  actions do
    read :read do
      primary?(true)
      description("The consumption rows of the caller's own tenant.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end
  end
end
