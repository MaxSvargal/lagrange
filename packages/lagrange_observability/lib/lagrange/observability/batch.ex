defmodule Lagrange.Observability.Batch do
  @moduledoc """
  One batch a source sent (`observability/FR-015`, `FR-023`): its records,
  each a metric, an event or a state with the shared dimensions, kept once
  per source and sequence number, with the count of attributes dropped,
  in the day partition of its `seq` until folded and expired (`FR-017`).
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("observability_batches")

    references do
      reference(:source, on_delete: :delete)
    end
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("a source's batch, written under its token and read by operators only")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :seq, :integer do
      allow_nil?(false)
      public?(true)
    end

    attribute :received_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :payload, :map do
      allow_nil?(false)
      public?(true)
    end

    attribute :dropped_attributes, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    attribute(:folded_at, :utc_datetime_usec, public?: true)
  end

  relationships do
    belongs_to :source, Lagrange.Observability.Source do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      description("Every batch; operators only.")
      primary?(true)
    end

    create :receive do
      description(
        "Keeps a source's batch once per sequence number; a repeat is refused by the identity."
      )

      accept([:seq, :payload, :source_id, :dropped_attributes])
      change(set_attribute(:received_at, &DateTime.utc_now/0))
      change(Lagrange.Observability.Live.PublishBatch)
    end
  end

  identities do
    identity(:once_per_sequence, [:source_id, :seq])
  end
end
