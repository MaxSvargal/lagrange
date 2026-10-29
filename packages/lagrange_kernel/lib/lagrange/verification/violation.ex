defmodule Lagrange.Verification.Violation do
  @moduledoc """
  An `ensures`, `invariant` or step `requires` that did not hold while
  verification was recording (`verification/FR-005`). One row per subject,
  check and tenant; a repeat bumps `count` and `last_seen_at`.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Verification,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("verification_violations")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "operator telemetry like ClientError: read across tenants by operators and never by a tenant"
    )
  end

  tenant_content do
    key(:tenant_id)
    kept("verification/FR-005: names a check and a subject, holds no tenant content")
    unowned_rows("a violation in a platform action names no organization")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :subject, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :check, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:ensures, :invariant, :requires])
    end

    attribute :function, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute(:tenant_id, :uuid, public?: true)
    attribute(:run_id, :uuid, public?: true)

    attribute :detail, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :count, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
      constraints(min: 1)
    end

    attribute :first_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end

    attribute :last_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end
  end

  actions do
    read :read do
      description("Every recorded violation, across tenants; operators only.")
      primary?(true)
      pagination(offset?: true, keyset?: true, required?: false, countable: true)
    end

    create :record do
      description("""
      Records one violation, or bumps the count and last sighting of the row
      its subject, check and tenant already have.
      """)

      accept([:subject, :check, :function, :tenant_id, :run_id, :detail])
      upsert?(true)
      upsert_identity(:one_row_per_check)
      upsert_fields([:function, :run_id, :detail, :last_seen_at])
      change(atomic_update(:count, expr(count + 1)))
    end
  end

  identities do
    identity(:one_row_per_check, [:subject, :check, :tenant_id], nils_distinct?: false)
  end
end
