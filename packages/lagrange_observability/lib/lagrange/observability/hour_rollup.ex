defmodule Lagrange.Observability.HourRollup do
  @moduledoc """
  One metric's aggregate for one hour on one node or source, per tag set,
  recomputed from its minute rollups (`observability/FR-018`).
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("observability_hour_rollups")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("platform aggregates read by operators; tags never hold a tenant id")
  end

  attributes do
    attribute :metric, :string do
      allow_nil?(false)
      public?(true)
      primary_key?(true)
    end

    attribute :hour, :utc_datetime do
      allow_nil?(false)
      public?(true)
      primary_key?(true)
    end

    attribute :node, :string do
      allow_nil?(false)
      public?(true)
      primary_key?(true)
    end

    attribute :tags_key, :string do
      allow_nil?(false)
      public?(true)
      primary_key?(true)
      default("")
      constraints(allow_empty?: true, trim?: false)
    end

    attribute :tags, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:counter, :sum, :distribution, :last_value, :gauge])
    end

    attribute :count, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    attribute(:value, :float, public?: true)
    attribute(:min, :float, public?: true)
    attribute(:max, :float, public?: true)
  end

  actions do
    read :read do
      description("Every hour rollup; operators only.")
      primary?(true)
    end

    create :record do
      description("Writes one hour's aggregate, replacing the earlier write of it.")
      accept([:metric, :hour, :node, :tags, :tags_key, :kind, :count, :value, :min, :max])
      upsert?(true)
      upsert_identity(:per_hour)
      upsert_fields([:tags, :kind, :count, :value, :min, :max])
    end
  end

  identities do
    identity(:per_hour, [:metric, :hour, :node, :tags_key])
  end
end
