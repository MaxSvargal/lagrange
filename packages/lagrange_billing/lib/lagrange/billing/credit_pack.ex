defmodule Lagrange.Billing.CreditPack do
  @moduledoc """
  One credit pack of the product's price list (`billing/FR-022`): `credits`
  bought for a one-off payment, a price per currency in its minor unit
  (`%{"RUB" => 99000}`), spendable for `validity_months` from the purchase.

  The seed writes a pack only when its key is new, so an operator's edit
  outlives a deploy.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("billing_credit_packs")
  end

  policies do
    policy action_type(:read) do
      authorize_if(always())
    end

    policy action_type([:create, :update, :destroy]) do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("the product's price list, like Plan: every tenant reads the same packs")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, max_length: 64, match: ~r/\A[a-z0-9_-]+\z/)
    end

    attribute :credits, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :prices, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :validity_months, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every pack. Anyone may read the price list.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :seed do
      description("""
      Writes one pack from the product's seed, keyed on `key`. A pack already
      stored keeps what the operator made of it.
      """)

      accept([:key, :credits, :prices, :validity_months])
      change(Lagrange.Billing.Changes.CastPrices)
      upsert?(true)
      upsert_identity(:unique_key)
      upsert_fields([])
      upsert_condition(expr(false))
      return_skipped_upsert?(true)
    end

    update :update do
      description("An operator's change to a pack's credits, prices or validity.")
      require_atomic?(false)
      accept([:credits, :prices, :validity_months])
      change(Lagrange.Billing.Changes.CastPrices)
    end
  end

  identities do
    identity(:unique_key, [:key])
  end

  @doc "The pack's price in `currency`'s minor unit, or nil when it has none."
  @spec price(t(), String.t() | atom()) :: non_neg_integer() | nil
  def price(%__MODULE__{prices: prices}, currency),
    do: Map.get(prices, PaymentProviders.Money.normalize(currency))
end
