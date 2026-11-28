defmodule Lagrange.Hosting.HostRequest do
  @moduledoc """
  A host a project's application or agent needed beyond its grants: one it was
  refused (`origin: :refused`), one the coder declared (`origin: :declared`),
  or one a person revoked that no request had named (`origin: :revoked`).
  The row is the settings section's record of the host: when it was granted,
  and which run asked for it.

  ## One row per project, host and port

  `:record` upserts on that identity, adding to `count` and moving
  `last_seen_at` while `first_seen_at` keeps the first sighting. A sighting no
  grant covers is granted at once, as an `:agent` `Lagrange.Hosting.NetworkGrant`
  in the same transaction, and the row is `:allowed`. A row the person revoked
  is `:dismissed` and stays so: later sightings only count, and nothing grants
  it again until the person allows it. A dismissed row with a nil `port`
  stands for a revoked every-port grant, and keeps every port of its host from
  being granted on request.

  ## At most 100 rows per project not revoked

  `Changes.Record` counts the rows not `:dismissed` under the project's advisory
  lock (`Lagrange.Hosting.AdvisoryLock.with_project/2`), which `:allow` and
  `:dismiss` take too. Over the cap a new host is refused.

  ## Allowing again grants, in the same transaction

  `:allow` creates a `:person` `Lagrange.Hosting.NetworkGrant` as the allowing
  actor and closes the row. The grant is validated like any other, so a
  recorded address the platform refuses (a private one, say) fails the allow
  with the refusal's class, and the row stays as it was.

  ## `host` is chosen by tenant code

  It is data wherever it is shown. Surfaces act on the row's id, never on the
  string.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource],
    notifiers: [Ash.Notifier.PubSub]

  alias Lagrange.Hosting.ApplicationSecret.Changes.OwnFromProject
  alias Lagrange.Hosting.HostRequest.Changes

  postgres do
    table("hosting_host_requests")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_host_requests_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end

    policy action(:record) do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  pub_sub do
    module(Lagrange.Hosting.PubSubBroadcast)
    prefix("host_requests")

    publish_all(:create, [:owner_ref, :project_ref])
    publish_all(:update, [:owner_ref, :project_ref])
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

    attribute :host, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :port, :integer do
      public?(true)
      constraints(min: 1, max: 65_535)
    end

    attribute :origin, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:refused, :declared, :revoked])
    end

    attribute :reason, :string do
      public?(true)
    end

    attribute :count, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :first_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :last_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:open, :allowed, :dismissed])
    end

    attribute :decided_at, :utc_datetime_usec do
      public?(true)
    end

    attribute :run_ref, :uuid do
      public?(true)
    end

    update_timestamp(:updated_at, public?: true)
  end

  actions do
    read :read do
      description("The owner's host requests, every state.")
      primary?(true)
    end

    create :record do
      description("""
      Records sightings of a host for a project: the first grants the host and
      creates an allowed row, later ones add to its count and move its
      last-seen time. A revoked row stays revoked. A new host is refused while
      the project holds 100 rows not revoked. The platform's alone.
      """)

      accept([:host, :port, :origin, :reason, :run_ref])
      require_attributes([:port])
      upsert?(true)
      upsert_identity(:unique_request)

      upsert_fields([
        :count,
        :last_seen_at,
        :state,
        :decided_at,
        :reason,
        :run_ref,
        :updated_at
      ])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      argument :count, :integer do
        default(1)
        constraints(min: 1)
      end

      argument(:seen_at, :utc_datetime_usec)

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(OwnFromProject)
      change(Changes.Record)
    end

    update :allow do
      description("""
      Grants the host to the project as the allowing person, and marks the
      request allowed, in one transaction. A host the platform refuses is not
      granted and the request stays as it was.
      """)

      accept([])
      require_atomic?(false)
      change(Changes.LockProject)
      change(set_attribute(:state, :allowed))
      change(set_attribute(:decided_at, &DateTime.utc_now/0))
      change(Changes.Grant)
    end

    create :dismiss do
      description("""
      Marks a host and port revoked (a nil port is every port), creating the
      row when no request named it. Later sightings never grant it again; only
      `:allow` does.
      """)

      accept([:host, :port])
      upsert?(true)
      upsert_identity(:unique_request)
      upsert_fields([:state, :decided_at, :updated_at])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(OwnFromProject)
      change(Changes.LockProject)
      change(set_attribute(:origin, :revoked))
      change(set_attribute(:count, 0))
      change(set_attribute(:first_seen_at, &DateTime.utc_now/0))
      change(set_attribute(:last_seen_at, &DateTime.utc_now/0))
      change(set_attribute(:state, :dismissed))
      change(set_attribute(:decided_at, &DateTime.utc_now/0))
    end

    read :open_for_project do
      description(
        "One project's requests it does not hold a grant for, most recently seen first."
      )

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref) and state != :allowed))
      prepare(build(sort: [last_seen_at: :desc]))
    end

    read :for_project do
      description("One project's requests, every state, most recently seen first.")

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
      prepare(build(sort: [last_seen_at: :desc]))
    end
  end

  identities do
    identity(:unique_request, [:project_ref, :host, :port], nils_distinct?: false)
  end

  @doc "The most requests not revoked one project holds."
  @spec cap() :: pos_integer()
  def cap, do: 100
end
