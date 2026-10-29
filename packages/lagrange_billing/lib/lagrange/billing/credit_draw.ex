defmodule Lagrange.Billing.CreditDraw do
  @moduledoc """
  What a tenant's grants have covered in one billing period
  (`billing/FR-023`): `accounted_credits` is the consumption past the
  allowance already settled against grants, `drawn_credits` the part the
  grants paid. Overage is reported net of `drawn_credits`, so a credit is
  never both drawn and billed.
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
    table("billing_credit_draws")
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
    kept("tenancy/FR-014: drawn credits stay reconcilable with reported overage")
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

    attribute :accounted_credits, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    attribute :drawn_credits, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    defaults([])

    read :read do
      primary?(true)
      description("The tenant's settled draws, one per period.")
    end

    create :settle do
      description("Writes the period's figures, replacing the ones stored.")
      accept([:tenant_id, :period_start, :accounted_credits, :drawn_credits])
      upsert?(true)
      upsert_identity(:one_per_period)
      upsert_fields([:accounted_credits, :drawn_credits, :updated_at])
    end
  end

  identities do
    identity(:one_per_period, [:tenant_id, :period_start])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
