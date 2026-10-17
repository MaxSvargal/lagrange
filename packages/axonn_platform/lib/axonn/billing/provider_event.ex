defmodule Axonn.Billing.ProviderEvent do
  @moduledoc """
  One verified event from a payment provider, stored before it is processed.

  `receive` is an upsert on `(provider, event_ref)` that changes nothing on
  conflict, so a replayed delivery is one row and one processing job. It
  enqueues `Axonn.Billing.Workers.ProcessEvent` in the same transaction.
  Processing sets `outcome` and, on failure, `error`; `retry` sends a failed
  event through processing again.

  Not tenant-scoped: the event is stored before processing resolves the
  customer to a tenant. `tenant_id` is filled in then, as an admin filter.
  """
  use Ash.Resource,
    otp_app: :axonn,
    domain: Axonn.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource.OperatorAccess, Axonn.Resource]

  @outcomes [:received, :processed, :ignored, :failed]

  @doc "What processing can make of an event."
  def outcomes, do: @outcomes

  postgres do
    table("billing_provider_events")

    custom_indexes do
      index([:outcome, :inserted_at])
      index([:tenant_id, :inserted_at])
    end
  end

  policies do
    # Operators and platform admins only, through the bypasses; no tenant
    # reads provider events.
    policy always() do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "stored before processing resolves the provider's customer to a tenant; " <>
        "tenant_id is a column the admin filters on, and no tenant reads events"
    )
  end

  tenant_content do
    key(:tenant_id)
    kept("tenancy/FR-014: billing history stays resolvable")
    unowned_rows("provider events for an unknown customer name no organization")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :provider, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :event_ref, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :event_type, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :payload, :map do
      allow_nil?(false)
      public?(true)
    end

    attribute :occurred_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :outcome, :atom do
      allow_nil?(false)
      public?(true)
      default(:received)
      constraints(one_of: @outcomes)
    end

    attribute :error, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :tenant_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every stored provider event. Operators only.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :receive do
      description("""
      Stores a verified event and enqueues its processing, in one transaction.
      A replay of a stored event changes nothing and enqueues nothing.
      """)

      accept([:provider, :event_ref, :event_type, :payload, :occurred_at])
      upsert?(true)
      upsert_identity(:unique_event)
      upsert_fields([])
      upsert_condition(expr(false))
      return_skipped_upsert?(true)

      change(Axonn.Billing.Changes.EnqueueProcessing)
    end

    update :retry do
      description("""
      Sends a stored event through processing again, as when the plan it
      names has since been seeded.
      """)

      accept([])
      require_atomic?(false)
      change(set_attribute(:outcome, :received))
      change(set_attribute(:error, nil))
      change(Axonn.Billing.Changes.EnqueueProcessing)
    end

    update :settle do
      description("Records what processing made of the event.")
      accept([:outcome, :error, :tenant_id])
    end
  end

  identities do
    identity(:unique_event, [:provider, :event_ref])
  end
end
