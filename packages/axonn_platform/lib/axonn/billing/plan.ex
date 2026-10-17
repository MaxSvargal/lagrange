defmodule Axonn.Billing.Plan do
  @moduledoc """
  One entry of the platform's price list.

  `tier` is what `Axonn.Tenancy.Tenant.plan` becomes while a subscription to
  this plan is active or past due. `included_tokens` is the platform-funded
  allowance per billing period, shown in credits (`Axonn.Tenancy.Plans`);
  tokens above it are overage. A plan with no `monthly_price_usd` is sold by
  contact. `provider_refs`
  maps a provider key to its references for the plan,
  `%{"stripe" => %{"price" => "price_…", "meter_price" => "price_…"}}`.

  Only `mix axonn.billing.seed_plans` writes rows.
  """
  use Ash.Resource,
    otp_app: :axonn,
    domain: Axonn.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource.OperatorAccess, Axonn.Resource]

  postgres do
    table("billing_plans")
  end

  policies do
    # The price list is public to every signed-in caller: the settings page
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
      constraints(one_of: Axonn.Tenancy.Plans.keys())
    end

    attribute :included_tokens, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :monthly_price_usd, :decimal do
      allow_nil?(true)
      public?(true)
      constraints(min: 0)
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

      accept([:key, :tier, :included_tokens, :monthly_price_usd, :features, :provider_refs])
      upsert?(true)
      upsert_identity(:unique_key)

      upsert_fields([
        :tier,
        :included_tokens,
        :monthly_price_usd,
        :features,
        :provider_refs,
        :updated_at
      ])
    end
  end

  identities do
    identity(:unique_key, [:key])
  end
end
