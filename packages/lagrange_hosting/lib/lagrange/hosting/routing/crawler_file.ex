defmodule Lagrange.Hosting.Routing.CrawlerFile do
  @moduledoc """
  The crawler file one environment's hostnames answer `/robots.txt` with.

  Shaped after `Lagrange.Hosting.Routing.DomainRegistration`: no `multitenancy` block and
  a denormalised `tenant_id`, because `Lagrange.Hosting.Routing.RouteSource` reconciles
  every tenant's routes at once with no tenant context by construction.

  Per environment, not per project: a hostname belongs to one environment, so
  "crawlers out of the preview, into production" can't be said by a
  project-wide value.

  `content` is not `sensitive?`: the file exists to be served to anybody who
  asks, and redacting it would only hide it from the settings page that shows
  it back.

  Text past the bound is refused rather than truncated, since a truncated
  `Disallow` line can admit what the whole line refused. `trim?: false`
  because a crawler file's trailing newline is part of the file.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting.Routing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  @max_length 8192

  postgres do
    table("crawler_files")

    custom_indexes do
      index([:tenant_id, :id], name: "crawler_files_tenant_id_id_index", concurrently: true)
    end

    # An environment's file goes with the environment. It has no meaning
    # without the hostnames that serve it, and a row outliving its environment
    # would only be carried into the reconciler's read for nothing.
    references do
      reference(:environment, on_delete: :delete)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # ⚠️ Through `OwnsEnvironment`, never `tenant_id == ^context(:tenant_id)`: on
    # a create `tenant_id` is caller input, and comparing it checks the caller's
    # claim against itself, a cross-tenant breach.
    policy action_type(:create) do
      authorize_if(Lagrange.Hosting.Routing.Checks.OwnsEnvironment)
    end

    policy action_type([:update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :content, :string do
      allow_nil?(false)
      public?(true)
      constraints(max_length: @max_length, trim?: false)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :environment,
               Lagrange.Hosting.Environment do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Crawler files belonging to the caller's tenant.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :for_environment do
      description("""
      The one crawler file an environment holds, if any -- what the settings
      surface shows back for the environment it names.
      """)

      get?(true)
      argument(:environment_id, :uuid, allow_nil?: false)
      filter(expr(environment_id == ^arg(:environment_id)))
    end

    read :for_edge do
      description("""
      Every crawler file held by any of `environment_ids`, in one read. What
      `Lagrange.Hosting.Routing.RouteSource` asks on the reconciler's timer, un-scoped for
      the reason that module gives; one query per hostname would slow the
      reconcile exactly as routing grew more important to restore.
      """)

      argument(:environment_ids, {:array, :uuid}, allow_nil?: false)
      filter(expr(environment_id in ^arg(:environment_ids)))
    end

    create :put do
      description("""
      Saves an environment's crawler file, replacing the one it held. Upserts on
      `unique_crawler_file`, so a second save is the same call as the first and
      the database is where "one per environment" is actually true. There is no
      update: there is nothing to edit a file from, only text to replace it with.
      """)

      accept([:content, :environment_id, :tenant_id])
      upsert?(true)
      upsert_identity(:unique_crawler_file)
      upsert_fields([:content, :updated_at])

      change(Lagrange.Hosting.Routing.Changes.PushCrawlerFile)
    end

    destroy :clear do
      description("""
      Removes an environment's crawler file. The hostname then answers
      `/robots.txt` from the application again, as it did before one was saved.
      """)

      primary?(true)
      require_atomic?(false)

      change(Lagrange.Hosting.Routing.Changes.PushCrawlerFile)
    end
  end

  identities do
    identity(:unique_crawler_file, [:environment_id])
  end

  @doc "The stored bound, in characters -- what `max_length` counts."
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length
end
