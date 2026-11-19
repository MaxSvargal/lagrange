defmodule Lagrange.Observability.State do
  @moduledoc """
  The current value of one observed subject (`observability/FR-020`): a
  state record replaces it, and a change of value leaves one `StateEvent`.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("observability_states")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("the platform's own subjects read by operators, never by a tenant")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :subject_kind, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :subject_key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :value, :map do
      allow_nil?(false)
      public?(true)
    end

    attribute(:source_id, :uuid, public?: true)

    attribute :changed_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      description("Every subject's current value.")
      primary?(true)
    end

    create :put do
      description(
        "Replaces the subject's value with one observed `at` or later; a changed value leaves one event."
      )

      accept([:subject_kind, :subject_key, :value, :source_id])
      argument(:at, :utc_datetime_usec)
      upsert?(true)
      upsert_identity(:per_subject)
      upsert_fields([:value, :source_id, :changed_at])
      change(Lagrange.Observability.State.Put)
    end
  end

  identities do
    identity(:per_subject, [:subject_kind, :subject_key])
  end
end
