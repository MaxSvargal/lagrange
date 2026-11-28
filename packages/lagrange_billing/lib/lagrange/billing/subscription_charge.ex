defmodule Lagrange.Billing.SubscriptionCharge do
  @moduledoc """
  One charge a subscription asked the provider for (`billing/FR-003`,
  `FR-004`): a checkout that starts it, a period's renewal attempt or a plan
  change's prorated difference. `key` is the provider's idempotency key, so
  a charge asked for twice is one row and one payment.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  @kinds [:start, :renewal, :plan_change]
  @states [:pending, :paid, :declined, :requires_action, :mismatch, :abandoned]

  postgres do
    table("billing_subscription_charges")

    custom_indexes do
      index([:subscription_id])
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
    kept("tenancy/FR-014: charges stay reconcilable with the provider's payments")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :subscription_id, :uuid do
      public?(true)
    end

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: @kinds)
    end

    attribute :plan_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :period_start, :utc_datetime_usec do
      public?(true)
    end

    attribute :attempt, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
      constraints(min: 1)
    end

    attribute :amount, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :overage_credits, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    attribute :overage_amount, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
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

    attribute :provider, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :ref, :string do
      public?(true)
    end

    attribute :test, :boolean do
      description("Whether the provider took it in test mode, moving no money.")
      allow_nil?(false)
      default(false)
      public?(true)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:pending)
      constraints(one_of: @states)
    end

    attribute :action_url, :string do
      public?(true)
    end

    attribute :reason, :string do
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
      description("The tenant's subscription charges.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :by_payment do
      description("The charge a provider's payment `ref` was made for.")
      get?(true)
      argument(:provider, :string, allow_nil?: false)
      argument(:ref, :string, allow_nil?: false)
      filter(expr(provider == ^arg(:provider) and ref == ^arg(:ref)))
    end

    create :open do
      description("""
      Records a charge before the provider is asked for it. A charge already
      recorded under the key is returned as it stands.
      """)

      accept([
        :tenant_id,
        :subscription_id,
        :kind,
        :plan_id,
        :key,
        :period_start,
        :attempt,
        :amount,
        :overage_credits,
        :overage_amount,
        :currency,
        :list_amount,
        :list_currency,
        :rate,
        :provider
      ])

      change(Lagrange.Billing.Changes.MarkTest)
      upsert?(true)
      upsert_identity(:unique_key)
      upsert_fields([:updated_at])
    end

    update :settle do
      description("Records what the provider answered for the charge.")
      require_atomic?(false)
      accept([:ref, :state, :action_url, :reason, :subscription_id])

      change(fn changeset, _context ->
        if Ash.Changeset.get_attribute(changeset, :state) == :paid and
             is_nil(changeset.data.paid_at),
           do: Ash.Changeset.force_change_attribute(changeset, :paid_at, DateTime.utc_now()),
           else: changeset
      end)
    end
  end

  identities do
    identity(:unique_key, [:key], all_tenants?: true)
    identity(:unique_payment, [:provider, :ref], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # ⚠️ A provider's notification names the payment before the tenant is known.
    global?(true)
  end
end
