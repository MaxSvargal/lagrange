defmodule Lagrange.Billing.ProviderEvent do
  @moduledoc """
  One verified event a payment provider once sent about a subscription,
  kept readable for history. Read-only.

  Not tenant-scoped: it was stored before its customer was resolved to a
  tenant. `tenant_id` is a column the admin filters on.
  """
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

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
  end

  identities do
    identity(:unique_event, [:provider, :event_ref])
  end
end
