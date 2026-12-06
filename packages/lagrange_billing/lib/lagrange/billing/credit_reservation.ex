defmodule Lagrange.Billing.CreditReservation do
  @moduledoc """
  Credits held for work in flight (`billing/FR-032`, `billing/FR-033`): the
  amount held, where it came from (`allowance_held` of the plan's included
  credits and `grant_holds` per grant), the parts settled and when an
  abandoned hold is released. One row per tenant and key; written only by
  `Lagrange.Billing.CreditReservations`, under the tenant's lock.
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
    table("billing_credit_reservations")

    custom_indexes do
      index([:closed_at, :hold_until])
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
    kept("tenancy/FR-014: held credits stay reconcilable with the grants they came from")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, trim?: false)
    end

    attribute :credits, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :allowance_held, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :grant_holds, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :parts, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :settled_credits, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    attribute :hold_until, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :closed_at, :utc_datetime_usec do
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    defaults([])

    read :read do
      primary?(true)
      description("The tenant's reservations.")
    end

    read :by_key do
      description("The reservation a key names.")
      get?(true)
      argument(:key, :string, allow_nil?: false)
      filter(expr(key == ^arg(:key)))
    end

    read :open_until do
      description("Open reservations whose hold time is before `now`, across tenants.")
      argument(:now, :utc_datetime_usec, allow_nil?: false)
      multitenancy(:allow_global)
      filter(expr(is_nil(closed_at) and hold_until <= ^arg(:now)))
    end

    read :relevant do
      description("The tenant's open reservations and those closed in `[from, to)`.")
      argument(:from, :utc_datetime_usec, allow_nil?: false)
      argument(:to, :utc_datetime_usec, allow_nil?: false)

      filter(expr(is_nil(closed_at) or (closed_at >= ^arg(:from) and closed_at < ^arg(:to))))
    end

    create :hold do
      description("Opens a reservation whose credits the caller has already taken.")
      accept([:tenant_id, :key, :credits, :allowance_held, :grant_holds, :hold_until])
    end

    update :settle do
      description("Records the parts settled so far.")
      accept([:parts, :settled_credits])
    end

    update :close do
      description("Closes the reservation with what it settled.")
      accept([:settled_credits, :closed_at])
    end
  end

  identities do
    identity(:one_per_key, [:tenant_id, :key])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
