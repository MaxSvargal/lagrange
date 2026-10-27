defmodule Lagrange.Billing.UsageReport do
  @moduledoc """
  One overage report a tenant's billing period once sent to the provider's
  meter, kept readable for history. Nothing writes it any more: overage is a
  line of the renewal charge (`billing/FR-004`).
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("billing_usage_reports")

    custom_indexes do
      index([:tenant_id, :period_start])
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type([:create, :update, :destroy]) do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    kept("tenancy/FR-014: reported usage stays reconcilable")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :period_start, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :cumulative_tokens, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :reported_tokens, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :idempotency_key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :sent_at, :utc_datetime_usec do
      description("When the provider took the report; nil until then.")
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("The overage reports sent for the tenant.")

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
    identity(:unique_key, [:idempotency_key], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    global?(true)
  end
end
