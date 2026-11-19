defmodule Lagrange.Observability.StateEvent do
  @moduledoc """
  One change of an observed subject's value, from and to
  (`observability/FR-020`); a subject's history is its events, oldest first.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("observability_state_events")

    custom_indexes do
      index([:subject_kind, :subject_key, :changed_at])
    end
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

    attribute(:from, :map, public?: true)

    attribute :to, :map do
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
    create :append do
      description("Records one change of a subject's value.")
      accept([:subject_kind, :subject_key, :from, :to, :source_id, :changed_at])
    end

    read :history do
      description("A subject's changes, oldest first.")
      argument(:subject_kind, :string, allow_nil?: false)
      argument(:subject_key, :string, allow_nil?: false)
      filter(expr(subject_kind == ^arg(:subject_kind) and subject_key == ^arg(:subject_key)))
      prepare(build(sort: [changed_at: :asc]))
    end

    read :since do
      description("The changes of subjects of `kinds` at or after `from`, oldest first.")
      argument(:kinds, {:array, :string}, allow_nil?: false)
      argument(:from, :utc_datetime_usec, allow_nil?: false)
      filter(expr(subject_kind in ^arg(:kinds) and changed_at >= ^arg(:from)))
      prepare(build(sort: [changed_at: :asc]))
    end
  end
end
