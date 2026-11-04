defmodule Lagrange.Operators.AuditEvent do
  @moduledoc """
  One act by or on an operator.

  Append-only: the resource has create actions only, and a trigger on
  `operator_audit_events` refuses `UPDATE` and `DELETE`, so no code path,
  console or bulk action rewrites history.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Operators,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("operator_audit_events")

    references do
      # An entry for an operator the table does not hold fails the insert, and
      # the audited write with it.
      reference(:operator, on_delete: :restrict)
    end

    # The partial index behind `:record_read`'s upsert.
    identity_wheres_to_sql(read_once_per_hour: "read_hour IS NOT NULL")

    custom_indexes do
      index([:operator_id, :inserted_at])
      index([:tenant_id, :inserted_at])
      index([:inserted_at], name: "operator_audit_events_inserted_at_index", concurrently: true)

      index([:action, :inserted_at],
        name: "operator_audit_events_action_inserted_at_index",
        concurrently: true
      )
    end
  end

  policies do
    # Operators read the log; writes come from the audit change and the
    # operator's own actions, with `authorize?: false`.
    policy action_type(:read) do
      authorize_if(Lagrange.Operators.Checks.ActorIsOperator)
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "an operator act can name any tenant or none; tenant_id is a column the " <>
        "admin filters on, and no tenant reads this log"
    )
  end

  tenant_content do
    key(:tenant_id)
    kept("operator actions stay auditable after the organization goes")
    unowned_rows("operator actions that touch no organization name none")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :action, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :target_type, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :target_id, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :tenant_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    attribute :reason, :string do
      allow_nil?(true)
      public?(true)
    end

    # The sign-in entries' IP and user agent.
    attribute :metadata, :map do
      allow_nil?(true)
      public?(true)
    end

    # A page read's hour, truncated; null on every other entry. One read entry
    # per operator, page, tenant and hour.
    attribute :read_hour, :utc_datetime do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :operator, Lagrange.Operators.Operator do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every audit entry. Operators only; the admin screen sorts it.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :record do
      description("""
      Appends one entry. Called inside the audited action's transaction, so a
      failed entry fails the act it records.
      """)

      accept([:operator_id, :action, :target_type, :target_id, :tenant_id, :reason, :metadata])
    end

    create :record_read do
      description("""
      Records that an operator opened a tenant page, once per operator, page,
      tenant and hour. A reread within the hour matches the existing entry
      and writes nothing: the upsert's condition is false, so the append-only
      trigger never sees an `UPDATE`.
      """)

      accept([:operator_id, :target_id, :tenant_id, :read_hour])
      upsert?(true)
      upsert_identity(:read_once_per_hour)
      upsert_condition(expr(false))
      return_skipped_upsert?(true)

      change(set_attribute(:action, "read"))
      change(set_attribute(:target_type, "page"))
    end
  end

  identities do
    identity :read_once_per_hour, [:operator_id, :target_id, :tenant_id, :read_hour] do
      nils_distinct?(false)
      where(expr(not is_nil(read_hour)))
    end
  end
end
