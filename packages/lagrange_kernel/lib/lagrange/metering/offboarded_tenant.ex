defmodule Lagrange.Metering.OffboardedTenant do
  @moduledoc """
  The surrogate of an offboarded tenant, kept so a metering write that
  arrives after offboarding is stored under it (`metering/FR-031`).

  Holds only the keyed surrogate (`DeidentifyTenantRecords.surrogate_for/1`),
  never a tenant id, so the table names nobody. Written once, in the
  transaction that de-identifies the tenant's records; read by
  `Lagrange.Metering.Changes.DeidentifyLateWrite` on every metering write.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Metering,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  require Ash.Query

  postgres do
    table("offboarded_tenants")
  end

  policies do
    # Nothing here is tenant-reachable; callers run `authorize?: false`.
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform-only bookkeeping that holds a keyed surrogate and no tenant " <>
        "reference: every actor is forbidden and every caller runs authorize?: false"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :surrogate, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      description("Every offboarded tenant's surrogate. Platform-side only.")
      primary?(true)
    end

    create :mark do
      description("""
      Records that the tenant behind `surrogate` was offboarded. Idempotent:
      marking it again is the same row.
      """)

      accept([:surrogate])

      upsert?(true)
      upsert_identity(:unique_surrogate)
      upsert_fields([])
    end
  end

  identities do
    identity(:unique_surrogate, [:surrogate])
  end

  @doc "Whether the tenant behind `surrogate` was offboarded."
  @spec marked?(String.t()) :: boolean()
  def marked?(surrogate) when is_binary(surrogate) do
    __MODULE__
    |> Ash.Query.filter(surrogate == ^surrogate)
    |> Ash.exists?(authorize?: false)
  end
end
