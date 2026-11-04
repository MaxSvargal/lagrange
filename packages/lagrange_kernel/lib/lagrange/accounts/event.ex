defmodule Lagrange.Accounts.Event do
  @moduledoc """
  The durable audit record for identity acts.

  A log of **acts**, not a history of rows: withdrawal deletes the grant, and
  a logged act survives it. A row records:

    * *who* — `actor_user_id`, written by `ash_events` when the actor is an
      `Lagrange.Accounts.User` (`data.user_id` is the grant's *subject*);
    * *which organization* — `metadata.tenant_id`, set by
      `Lagrange.Accounts.Membership.Changes.RecordAuditSubject`, since a hard
      destroy's `data` carries nothing but the deleted row's id;
    * *when* — `occurred_at`.

  Audit only, no replay. Operators read it through the `platform_admin?`
  bypass; members read one organization through `:for_tenant`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshEvents.EventLog, Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("identity_events")

    custom_indexes do
      # Read newest-first through three windows: everything, one actor's acts,
      # and one tenant's. Without these every audit read is a full scan.
      index([:occurred_at], name: "identity_events_recent")
      index([:actor_user_id, :occurred_at], name: "identity_events_actor_recent")

      # An expression index: the tenant lives in `metadata`, queried as
      # `metadata->>'tenant_id'`, which a plain index on `metadata` would not serve.
      index(["(metadata->>'tenant_id')"], name: "identity_events_tenant")
    end
  end

  policies do
    # The platform-admin bypass is prepended by `Lagrange.Resource.OperatorAccess`.
    # `action(:for_tenant)`, never `action_type(:read)`: the default `:read`
    # returns the whole log across every organization.
    bypass action(:for_tenant) do
      authorize_if(
        {Lagrange.Accounts.Checks.ProductAllows,
         member: Lagrange.Accounts.Checks.ActorIsOrganizationMember}
      )
    end
  end

  event_log do
    # Time-ordered ids, so the log reads in the order the acts happened without
    # a sort on `occurred_at` that ties on same-microsecond writes.
    primary_key_type(Ash.Type.UUIDv7)

    # `allow_nil? true` (the default) is load-bearing: an act performed by the
    # platform, such as offboarding, has no user actor and must still be logged.
    persist_actor_primary_key(:actor_user_id, Lagrange.Accounts.User)
    advisory_lock_key_generator(Lagrange.Accounts.Event.LockKey)
  end

  tenant_isolation do
    isolated?(:by_check)

    reason(
      "the log is platform-wide; its one tenant view, :for_tenant, " <>
        "is admitted by " <>
        "Lagrange.Accounts.Checks.ActorIsOrganizationMember"
    )
  end

  # `ash_events` contributes `:create` and `:replay`; the reads are ours.
  actions do
    # Written out rather than `defaults([:read])` only to carry a description;
    # drop the pagination block and it silently stops paginating.
    read :read do
      primary?(true)

      description("""
      The whole identity audit log, across every organization. The
      tenant-scoped view of it is `:for_tenant`; this action is reachable only
      through the platform-admin bypass.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :for_tenant do
      description("Every recorded act concerning one organization, newest first.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      # The organization comes out of `metadata`: a withdrawal deletes its
      # subject row, so a join to the subject would drop those events.
      #
      # Compared as text rather than cast to `uuid`, so a non-UUID value under
      # this key fails to match instead of failing the whole read.
      filter(expr(fragment("? ->> 'tenant_id'", metadata) == type(^arg(:tenant_id), :string)))

      # `id` is UUIDv7, so it breaks ties in the order the acts happened rather
      # than arbitrarily — see `primary_key_type` above.
      prepare(build(sort: [occurred_at: :desc, id: :desc]))

      pagination(keyset?: true, default_limit: 50, required?: false)
    end
  end
end
