defmodule Lagrange.Billing.OrderNumber do
  @moduledoc """
  The order numbers the platform's AmeriaBank payments take
  (`design/FR-433`): one per key and generation, unique across every
  tenant, and never taken again once taken.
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
    table("billing_order_numbers")
  end

  policies do
    policy always() do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "the bank's order numbers are one space across the platform; " <>
        "a number taken by one tenant's payment is never another's"
    )
  end

  actions do
    read :read do
      primary?(true)
      description("Every number taken. Platform billing and operators only.")
    end

    create :take do
      description("Takes `number` for generation `generation` of `key`.")
      accept([:key, :generation, :number])
    end

    create :renumber do
      description("Takes `number` as the next generation of `key`.")
      accept([:key, :generation, :number])
    end

    read :current do
      description("The key's newest number.")
      get?(true)
      argument(:key, :string, allow_nil?: false)
      filter(expr(key == ^arg(:key)))
      prepare(build(sort: [generation: :desc], limit: 1))
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :generation, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :number, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1, max: 2_147_483_647)
    end

    create_timestamp(:taken_at, public?: true)
  end

  identities do
    identity(:unique_number, [:number], all_tenants?: true)
    identity(:one_number_per_generation, [:key, :generation], all_tenants?: true)
  end
end
