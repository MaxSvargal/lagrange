defmodule Lagrange.Accounts.Membership do
  @moduledoc """
  A grant of one user in one organization.

  No role or permission level: a user is a member or is not, and any member
  may act.

  `tenant_id` is an ordinary attribute, never a `multitenancy` key: membership
  records *which* organizations a user belongs to, so it cannot live inside
  one. Not a `belongs_to` to `Lagrange.Tenancy.Tenant` either: a cascading foreign
  key would end grants silently, while every ending must publish.

  Membership decides only whether a scope may be **built** for an
  organization, never what a built scope may read. `Lagrange.Accounts.Binding` is
  the one caller that asks it about a session. Reads are self-only; actions
  with no policy are refused except to the platform-operator bypass.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshEvents.Events, Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("memberships")

    custom_indexes do
      index([:tenant_id, :id], name: "memberships_tenant_id_id_index", concurrently: true)
      index([:granted_by_id], name: "memberships_granted_by_id_index")

      # The unique `(user_id, tenant_id)` index cannot answer "who belongs to
      # this tenant", which rosters and offboarding ask.
      index([:tenant_id], name: "memberships_by_tenant")
    end
  end

  policies do
    # The platform-admin bypass is prepended by `Lagrange.Resource.OperatorAccess`.
    # Scoped to this one action: the read policy below also guards the other
    # reads. A non-member falls through to `user_id == ^actor(:id)` and gets
    # nothing.
    bypass action(:roster_for_tenant) do
      authorize_if(
        {Lagrange.Accounts.Checks.ProductAllows,
         member: Lagrange.Accounts.Checks.ActorIsOrganizationMember}
      )
    end

    policy action_type(:read) do
      # `^actor(:id)` is `nil` when there is no actor, so this filters to no
      # rows rather than to all of them.
      authorize_if(expr(user_id == ^actor(:id)))
    end

    # `action(:withdraw)`, not `action_type(:destroy)`: a later destroy must
    # not silently inherit this authorization.
    policy action(:withdraw) do
      authorize_if(
        {Lagrange.Accounts.Checks.ProductAllows,
         member: Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization}
      )
    end
  end

  # Every grant and withdrawal writes a row in `Lagrange.Accounts.Event`; the
  # organization travels in metadata (see `Changes.RecordAuditSubject`).
  events do
    event_log(Lagrange.Accounts.Event)
  end

  tenant_isolation do
    isolated?(:by_check)

    reason(
      "the roster is admitted by " <>
        "Lagrange.Accounts.Checks.ActorIsOrganizationMember and :withdraw " <>
        "by ActorIsMemberOfMembershipsOrganization; every other read " <>
        "is the actor's own memberships"
    )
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

    attribute :granted_at, :utc_datetime_usec do
      allow_nil?(false)
      default(&DateTime.utc_now/0)
      public?(true)
    end
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    # Who caused this grant. `nil` means "granted by the platform", such as an
    # operator provisioning a tenant. An invitation acceptance names the
    # accepter and a founding names the founder.
    belongs_to :granted_by, Lagrange.Accounts.User do
      allow_nil?(true)
      public?(true)
    end

    # Read-only, for the admin's user list. A `has_one`, so no foreign key and
    # no cascade.
    has_one :tenant, Lagrange.Tenancy.Tenant do
      source_attribute(:tenant_id)
      destination_attribute(:id)
      public?(false)
    end
  end

  actions do
    # Written out rather than `defaults([:read])` only to carry a description;
    # drop the pagination block and it silently stops paginating.
    read :read do
      primary?(true)

      description("""
      The actor's own grants, and no one else's. An organization's roster is
      `:roster_for_tenant`.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :for_user do
      description("Every organization one user is a member of.")

      argument :user_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(user_id == ^arg(:user_id)))
      prepare(build(sort: [granted_at: :asc]))
    end

    read :for_user_in_tenant do
      description("The one membership binding a user to an organization, if it exists.")
      get?(true)

      argument :user_id, :uuid do
        allow_nil?(false)
      end

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(user_id == ^arg(:user_id) and tenant_id == ^arg(:tenant_id)))
    end

    read :for_tenant do
      description("Every grant referencing one organization.")

      # Read by `Lagrange.Accounts.TenantLifecycle`. Not a
      # roster: the read policy filters it to the asker's own row for everyone
      # but the platform-operator bypass.

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id)))
      prepare(build(sort: [granted_at: :asc]))
    end

    # Separate from `for_tenant` so the offboarding read keeps its narrow
    # authorization and this one carries its own bypass.
    read :roster_for_tenant do
      description("Every grant referencing one organization, read by a member of it.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id)))
      prepare(build(sort: [granted_at: :asc]))
    end

    create :grant do
      description("Grants a user membership in an organization.")
      accept([:user_id, :tenant_id])

      # `upsert?` rather than a duplicate-key error: a second grant is the
      # same grant, so asking twice is harmless.
      upsert?(true)
      upsert_identity(:unique_user_tenant)

      # The house tenant's members are operators' studio accounts only.
      validate(
        {Lagrange.Accounts.Validations.HouseAdmitsOperatorAccounts, admit: :operator_accounts}
      )

      change(Lagrange.Accounts.Membership.Changes.AttributeGrantToActor)
      change(Lagrange.Accounts.Membership.Changes.RecordAuditSubject)
      change(Lagrange.Accounts.Membership.Changes.TellAuthority)

      # Optional for receivers: lets a session refresh its organizations
      # without polling. Publishes after commit while `:withdraw` publishes
      # before; see `BroadcastMembershipChange` before making them match.
      change(
        {Lagrange.Accounts.Membership.Changes.BroadcastMembershipChange,
         message: :membership_granted}
      )
    end

    destroy :withdraw do
      description("Ends a grant. Emits the audit event that names the organization it ended in.")

      # The audit metadata and the broadcast read `changeset.data`, which a
      # fully atomic destroy would not load.
      require_atomic?(false)

      change(Lagrange.Accounts.Membership.Changes.RecordAuditSubject)

      # In the action, not a caller: without it a joining-enabled domain would
      # undo the withdrawal on the person's next sign-in.
      change(Lagrange.Accounts.Membership.Changes.RecordJoinExclusion)

      # In the action, not a caller: without it open sessions keep serving
      # the organization.
      change(
        {Lagrange.Accounts.Membership.Changes.BroadcastMembershipChange,
         message: :membership_withdrawn}
      )
    end
  end

  identities do
    # One membership per (user, organization). Two rows would make withdrawal
    # ambiguous — which of them ended? — and would let one of them survive it.
    identity(:unique_user_tenant, [:user_id, :tenant_id])
  end
end
