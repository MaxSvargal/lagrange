defmodule Lagrange.Hosting.Installation do
  @moduledoc """
  One catalog item installed in a project's application, with its version and
  who installed it last (`sandbox/FR-243`). Owner-scoped like
  `Lagrange.Hosting.ApplicationSecret`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Hosting.ApplicationSecret.Changes

  postgres do
    table("hosting_installations")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_installations_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :item, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :version, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :installed_by, :string do
      description("`person:<id>` or `run:<id>:<role>`.")
      allow_nil?(false)
      public?(true)
    end

    attribute :installed_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every recorded install, across projects; policies narrow it to the actor's.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :for_project do
      description("The items installed in one project, by item id.")

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
      prepare(build(sort: [item: :asc]))
    end

    create :record do
      description("Records an install; installing the item again updates the same record.")
      accept([:item, :version, :installed_by])
      upsert?(true)
      upsert_identity(:unique_item)
      upsert_fields([:version, :installed_by, :installed_at])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(set_attribute(:installed_at, &DateTime.utc_now/0))
      change(Changes.OwnFromProject)
    end

    destroy :remove do
      description("Forgets an install; the item's code stays in the application.")
    end
  end

  identities do
    identity(:unique_item, [:project_ref, :item])
  end
end
