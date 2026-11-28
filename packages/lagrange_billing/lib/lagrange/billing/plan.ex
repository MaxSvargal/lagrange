defmodule Lagrange.Billing.Plan do
  @moduledoc """
  One entry of the platform's price list.

  `tier` is what `Lagrange.Tenancy.Tenant.plan` becomes while a subscription to
  this plan is active or past due. `included_tokens` is the platform-funded
  allowance per billing period, shown in credits (`Lagrange.Tenancy.Plans`);
  tokens above it are overage, and a plan with none has no allowance cap. `prices` maps an ISO 4217 code to the monthly
  price in that currency's minor unit, `%{"USD" => 2500, "RUB" => 250000}`
  (`billing/FR-020`); a plan with no prices is sold by contact.
  `overage_prices` maps a code to the price of one credit past the allowance
  in the same unit (`billing/FR-004`); a currency it lacks bills no overage. `provider_refs`
  maps a provider key to its references for the plan,
  `%{"stripe" => %{"price" => "price_…", "meter_price" => "price_…"}}`.

  Only `mix lagrange.billing.seed_plans` writes rows.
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
    table("billing_plans")
  end

  policies do
    # ⚠️ The price list is public to every signed-in caller: the settings page
    # offers its plans to a free tenant.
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
    reason("the platform's price list: every tenant reads the same plans")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, max_length: 64)
    end

    attribute :tier, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: Lagrange.Tenancy.Plans.keys())
    end

    attribute :included_tokens, :integer do
      allow_nil?(true)
      public?(true)
      constraints(min: 0)
    end

    attribute :prices, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :overage_prices, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :features, {:array, :string} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :provider_refs, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  calculations do
    calculate :unpriced?, :boolean, Lagrange.Billing.Calculations.Unpriced do
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every plan. Anyone may read the catalogue; only its seed writes it.")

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
      Writes one plan from the seed file, keyed on `key`. Seeding twice leaves
      one row, carrying the file's latest values.
      """)

      accept([:key, :tier, :included_tokens, :prices, :overage_prices, :features, :provider_refs])
      change(Lagrange.Billing.Changes.CastPrices)
      upsert?(true)
      upsert_identity(:unique_key)

      upsert_fields([
        :tier,
        :included_tokens,
        :prices,
        :overage_prices,
        :features,
        :provider_refs,
        :updated_at
      ])
    end
  end

  @doc "The plan's monthly price in `currency`'s minor unit, or nil when it has none."
  @spec price(t(), String.t() | atom()) :: non_neg_integer() | nil
  def price(%__MODULE__{prices: prices}, currency),
    do: Map.get(prices, LagrangePayments.Money.normalize(currency))

  @doc "The price of one overage credit in `currency`'s minor unit, or nil when it has none."
  @spec overage_price(t(), String.t() | atom()) :: non_neg_integer() | nil
  def overage_price(%__MODULE__{overage_prices: prices}, currency),
    do: Map.get(prices, LagrangePayments.Money.normalize(currency))

  identities do
    identity(:unique_key, [:key])
  end
end
