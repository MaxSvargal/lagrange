defmodule Lagrange.Accounts.JoinExclusion do
  @moduledoc """
  The memory that a person was withdrawn from an organization, so a verified
  domain does not offer it back to them.

  A table of its own, not a tombstone in `Lagrange.Accounts.Membership` (which
  upserts on `(user_id, tenant_id)` and would collide with an invitation's
  re-grant), and not derived from `Lagrange.Accounts.Event`: the log is history,
  this is a rule in force that accepting an invitation can lift.

  Nobody with an actor writes it. `Membership`'s `withdraw` records it and
  `Invitation`'s `accept` clears it, both with `authorize?: false`;
  `Lagrange.Accounts.DomainJoining` reads it the same way.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  postgres do
    table("join_exclusions")

    custom_indexes do
      index([:tenant_id, :id], name: "join_exclusions_tenant_id_id_index", concurrently: true)
    end
  end

  policies do
    # Nothing here is member-reachable; every caller runs `authorize?: false`.
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform-only bookkeeping: every actor is forbidden and every caller " <>
        "runs authorize?: false, so there is no tenant boundary to isolate on"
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

    attribute :user_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :excluded_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      description("Every exclusion. Platform-side only.")
      primary?(true)
    end

    read :for_user_in_tenant do
      description("The exclusion keeping one person from being offered one organization, if any.")
      get?(true)

      argument :user_id, :uuid do
        allow_nil?(false)
      end

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(user_id == ^arg(:user_id) and tenant_id == ^arg(:tenant_id)))
    end

    create :record do
      description("""
      Remembers that a person was withdrawn from an organization. A second
      withdrawal refreshes the time rather than adding a row.
      """)

      accept([:user_id, :tenant_id])
      upsert?(true)
      upsert_identity(:unique_exclusion)
      upsert_fields([:excluded_at])
      change(set_attribute(:excluded_at, &DateTime.utc_now/0))
    end

    destroy :clear do
      description("Lifts an exclusion. What accepting an invitation to the organization does.")
    end
  end

  identities do
    identity(:unique_exclusion, [:user_id, :tenant_id])
  end
end
