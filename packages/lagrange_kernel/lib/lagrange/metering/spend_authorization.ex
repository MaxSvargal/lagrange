defmodule Lagrange.Metering.SpendAuthorization do
  @moduledoc """
  One lift of a run's budget: who allowed the run to spend more, by how much
  and why (`metering/FR-037`). Kept as billing evidence after the tenant, as
  `Lagrange.Metering.ConsumptionRecord` is, and de-identified at offboarding.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Metering,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("spend_authorizations")

    custom_indexes do
      index([:tenant_ref, :occurred_at], name: "spend_authorizations_by_tenant")
      index([:run_ref], name: "spend_authorizations_by_run")
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_ref == ^context(:tenant_id)))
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
    key(:tenant_ref)
    kept("metering/FR-037: de-identified by finalize, kept as billing evidence")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_ref, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    attribute :run_ref, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    attribute :lifted_by, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:person, :operator, :upgrade, :renewal, :purchase])
    end

    # The person or operator who lifted; nil for a plan change or a renewal,
    # and after offboarding.
    attribute(:actor_ref, :string, public?: true, constraints: [trim?: false])

    attribute :amount_usd, :decimal do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute(:reason, :string, public?: true)

    attribute :occurred_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("The caller's tenant's spend authorisations, one per lift.")
      pagination(keyset?: true, offset?: true, countable: true, required?: false)
    end

    create :record do
      description("Records one lift of a run's budget.")

      accept([:tenant_ref, :run_ref, :lifted_by, :actor_ref, :amount_usd, :reason, :occurred_at])

      change(set_new_attribute(:occurred_at, &DateTime.utc_now/0))
      change(Lagrange.Metering.Changes.DeidentifyLateWrite)
    end

    update :deidentify do
      description("Rewrites the tenant reference at offboarding and forgets who lifted.")
      accept([:tenant_ref, :actor_ref])
    end
  end
end
