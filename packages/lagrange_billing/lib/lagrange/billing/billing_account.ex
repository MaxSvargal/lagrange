defmodule Lagrange.Billing.BillingAccount do
  @moduledoc """
  A tenant's customer at a payment provider: the provider key and its opaque
  customer reference. Webhooks name the customer, so event processing
  resolves the tenant through this row.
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
    table("billing_accounts")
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
    kept("tenancy/FR-014: billing history stays resolvable")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :provider, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :customer_ref, :string do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("The tenant's customer records at payment providers.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :ensure do
      description("""
      Records the tenant's customer at a provider. A second call for the same
      tenant and provider keeps the first customer reference.
      """)

      accept([:tenant_id, :provider, :customer_ref])
      upsert?(true)
      upsert_identity(:one_per_provider)
      upsert_fields([])
      upsert_condition(expr(false))
      return_skipped_upsert?(true)
    end
  end

  identities do
    identity(:one_per_provider, [:tenant_id, :provider])
    identity(:unique_customer, [:provider, :customer_ref], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # ⚠️ Event processing finds the account by the provider's customer before it
    # knows the tenant.
    global?(true)
  end
end
