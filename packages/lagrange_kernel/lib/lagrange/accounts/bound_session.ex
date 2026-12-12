defmodule Lagrange.Accounts.BoundSession do
  @moduledoc """
  One session bound to an organization: its person, the client address and
  user agent it bound from, its start and the time of the person's last
  request (`accounts/FR-066`, `accounts/FR-072`).

  A row is keyed by the session token's `jti`, so a person's two devices
  are two rows and a switch to another organization moves the session to a
  row in that one. `Lagrange.Accounts.BoundSessions` writes it from the
  request pipeline and the LiveView hook; no member writes it.

  A member lists the live sessions bound to their organization with
  `:live`: their own always, every member's when the product's access
  model lets them manage sessions (`Lagrange.Accounts.Checks.ProductAllows`).
  `:end_session` ends one under the same rule. Ending a session revokes its
  token, so its next request goes to sign-in, and tells its open live pages
  to leave at once (`accounts/FR-053`).
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Accounts.BoundSession.Changes.EndSession
  alias Lagrange.Accounts.BoundSession.Preparations.LiveOnly
  alias Lagrange.Accounts.Checks.ActorIsScopeMember
  alias Lagrange.Accounts.Checks.ProductAllows

  postgres do
    table("bound_sessions")

    custom_indexes do
      index([:tenant_id, :id], name: "bound_sessions_tenant_id_id_index", concurrently: true)

      index([:user_id],
        name: "bound_sessions_user_id_index",
        all_tenants?: true,
        concurrently: true
      )
    end
  end

  policies do
    # The pipeline's own writes and reads; every caller runs
    # `authorize?: false`.
    policy action([:record, :touch, :close, :forget, :by_jti, :of_user_everywhere]) do
      forbid_if(always())
    end

    policy action([:read, :live, :end_session]) do
      forbid_unless(expr(tenant_id == ^context(:tenant_id)))
      authorize_if(expr(user_id == ^actor(:id)))
      authorize_if({ProductAllows, member: ActorIsScopeMember})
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

    # The session token's id; never shown, and never the token itself.
    attribute :jti, :string do
      allow_nil?(false)
      sensitive?(true)
    end

    attribute :started_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :last_request_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :client_address, :string do
      public?(true)
    end

    attribute :user_agent, :string do
      public?(true)
    end
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      description("Sessions bound to the scope's organization, filtered by the read policy.")
      primary?(true)
    end

    read :live do
      description("""
      The sessions bound to the scope's organization whose token still signs
      in, latest request first: the actor's own, or every member's when the
      access model lets the actor manage sessions.
      """)

      prepare(build(sort: [last_request_at: :desc]))
      prepare(LiveOnly)
    end

    read :by_jti do
      description("The organization's row for one session token, if any.")
      get?(true)

      argument :jti, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      filter(expr(jti == ^arg(:jti)))
    end

    read :of_user_everywhere do
      description("Every session of one person, in every organization.")
      multitenancy(:bypass)

      argument :user_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(user_id == ^arg(:user_id)))
    end

    create :record do
      description("""
      Records a session bound to the organization, or the person's request
      on one already recorded.
      """)

      accept([:user_id, :jti, :client_address, :user_agent])
      upsert?(true)
      upsert_identity(:session)
      upsert_fields([:last_request_at])
      change(set_attribute(:started_at, &DateTime.utc_now/0))
      change(set_attribute(:last_request_at, &DateTime.utc_now/0))
    end

    update :touch do
      description("Records a request the person sent on the session.")
      accept([])
      change(set_attribute(:last_request_at, &DateTime.utc_now/0))
    end

    destroy :close do
      description("""
      Ends the session for the platform's own reason: idleness or the
      person's new password. Revokes its token and closes its live pages.
      """)

      require_atomic?(false)

      argument :reason, :atom do
        allow_nil?(false)
        constraints(one_of: [:idle, :password_changed])
      end

      change(EndSession)
    end

    destroy :end_session do
      description("""
      Ends a session bound to the organization, told with the reason
      `ended_by_member` and the acting member. Revokes its token and closes
      its live pages at once.
      """)

      require_atomic?(false)
      change(EndSession)
    end

    destroy :forget do
      description("""
      Drops the row of a session that left the organization by signing out
      or switching; its token is already handled by that path.
      """)
    end
  end

  identities do
    identity(:session, [:jti])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
