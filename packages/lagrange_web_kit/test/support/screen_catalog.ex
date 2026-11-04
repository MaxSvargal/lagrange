defmodule LagrangeWeb.Test.Catalog do
  @moduledoc "The screen tests' domain: units and the items measured in them."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(LagrangeWeb.Test.Catalog.Unit)
    resource(LagrangeWeb.Test.Catalog.Item)
  end
end

defmodule LagrangeWeb.Test.Catalog.Unit do
  @moduledoc "A unit of measure; a hidden one is read by nobody (`web-shell/FR-413/S2`)."
  use Ash.Resource,
    domain: LagrangeWeb.Test.Catalog,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table("screen_units")
    repo(Lagrange.Platform.TestRepo)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:hidden, :boolean, allow_nil?: false, default: false, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:title, :hidden], update: [:title]])
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(hidden == false))
    end

    policy action_type([:create, :update, :destroy]) do
      authorize_if(actor_present())
    end
  end
end

defmodule LagrangeWeb.Test.Catalog.Item do
  @moduledoc """
  An item its owner alone may edit, archive or delete. Archiving is refused
  only on a record the actor does not own, so asked of the resource alone it
  is allowed (`web-shell/FR-414/S1`).
  """
  use Ash.Resource,
    domain: LagrangeWeb.Test.Catalog,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table("screen_items")
    repo(Lagrange.Platform.TestRepo)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:price, :decimal, public?: true)
    attribute(:owner_id, :uuid, public?: true)
    attribute(:archived, :boolean, allow_nil?: false, default: false, public?: true)
  end

  relationships do
    belongs_to(:unit, LagrangeWeb.Test.Catalog.Unit, public?: true)
  end

  actions do
    defaults([
      :read,
      :destroy,
      create: [:name, :price, :owner_id, :unit_id],
      update: [:name, :price, :unit_id]
    ])

    update :archive do
      change(set_attribute(:archived, true))
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(always())
    end

    policy action_type(:create) do
      authorize_if(actor_present())
    end

    policy action([:update, :destroy]) do
      authorize_if(expr(owner_id == ^actor(:id)))
    end

    policy action(:archive) do
      forbid_if(expr(owner_id != ^actor(:id)))
      authorize_if(actor_present())
    end
  end
end
