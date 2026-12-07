defmodule Lagrange.Billing.CreditPurchase do
  @moduledoc """
  A tenant's order for one credit pack (`billing/FR-022`): the pack's
  credits, validity and price as they stood when bought, and the payment
  started for it. `PaymentProviders.Notification` marks it paid from the
  fetched payment, and only then is the grant made.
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
    table("billing_credit_purchases")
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
    kept("tenancy/FR-014: paid orders stay reconcilable")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :pack_key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :credits, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :validity_months, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :total_cents, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :currency, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :list_amount, :integer do
      public?(true)
      constraints(min: 0)
    end

    attribute :list_currency, :string do
      public?(true)
    end

    attribute :rate, :decimal do
      public?(true)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:open)
      constraints(one_of: [:open, :paid])
    end

    attribute :provider, :string do
      public?(true)
    end

    attribute :provider_ref, :string do
      public?(true)
    end

    attribute :test, :boolean do
      description("Whether the provider took it in test mode, moving no money.")
      allow_nil?(false)
      default(false)
      public?(true)
    end

    attribute :paid_at, :utc_datetime_usec do
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    defaults([])

    read :read do
      primary?(true)
      description("The tenant's pack orders.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :by_payment do
      description("The order a provider's payment `ref` was started for.")
      get?(true)
      argument(:provider, :string, allow_nil?: false)
      argument(:provider_ref, :string, allow_nil?: false)
      filter(expr(provider == ^arg(:provider) and provider_ref == ^arg(:provider_ref)))
    end

    create :open do
      description("An order for a pack, at the pack's credits, validity and price now.")

      accept([
        :tenant_id,
        :pack_key,
        :credits,
        :validity_months,
        :total_cents,
        :currency,
        :list_amount,
        :list_currency,
        :rate
      ])
    end

    update :started do
      description("Records the provider's payment started for the order.")
      require_atomic?(false)
      accept([:provider, :provider_ref])
      change(Lagrange.Billing.Changes.MarkTest)
    end

    update :mark_paid do
      description("""
      Marks an open order paid by the provider's payment. An order already
      paid is stale, which the notification reads as paid.
      """)

      require_atomic?(false)
      accept([:provider, :provider_ref])
      validate(attribute_equals(:state, :open), message: "is already paid")
      change(set_attribute(:state, :paid))
      change(set_attribute(:paid_at, &DateTime.utc_now/0))
      change(Lagrange.Billing.Changes.MarkTest)
    end
  end

  identities do
    identity(:unique_payment, [:provider, :provider_ref], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # ⚠️ A provider's notification names the payment before the tenant is known.
    global?(true)
  end
end
