defmodule Lagrange.Observability.Rollup do
  @moduledoc """
  One metric's aggregate for one minute on one node, per bounded tag set
  (`observability/FR-005`): a counter's count, a sum's total, a
  distribution's bucket counts or a last value; a gauge's sum, count,
  min and max folded from batches (`FR-018`).
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, AshOban]

  @retention_days 35

  @doc "The minute before which a rollup is pruned."
  @spec prune_cutoff() :: DateTime.t()
  def prune_cutoff, do: DateTime.add(DateTime.utc_now(), -@retention_days, :day)

  postgres do
    table("observability_rollups")

    custom_indexes do
      index([:metric, :minute], name: "observability_rollups_metric_minute_index")
      index([:minute], name: "observability_rollups_minute_index")
    end
  end

  policies do
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(action(:prune_expired))
    end

    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("platform aggregates read by operators; tags never hold a tenant id")
  end

  oban do
    scheduled_actions do
      schedule :prune, "53 3 * * *" do
        action(:prune_expired)
        queue(:observability)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Observability.Rollup.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :metric, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :minute, :utc_datetime do
      allow_nil?(false)
      public?(true)
    end

    attribute :node, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :tags, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :tags_key, :string do
      allow_nil?(false)
      public?(true)
      default("")
      constraints(allow_empty?: true, trim?: false)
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

    attribute :bounds, {:array, :integer} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :buckets, {:array, :integer} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      description("Every rollup row; operators only.")
      primary?(true)
    end

    create :record do
      description("Writes one minute's aggregate, replacing the node's earlier write of it.")

      accept([
        :metric,
        :minute,
        :node,
        :tags,
        :tags_key,
        :kind,
        :count,
        :value,
        :min,
        :max,
        :bounds,
        :buckets
      ])

      upsert?(true)
      upsert_identity(:per_minute)
      upsert_fields([:tags, :kind, :count, :value, :min, :max, :bounds, :buckets])
    end

    destroy :prune do
      description("Removes the rollups of minutes before `cutoff`.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(minute < ^arg(:cutoff))))
    end

    action :prune_expired do
      description("Runs `:prune` at the 35-day retention age; the `:prune` schedule calls it.")
      run(Lagrange.Resource.Actions.Prune)
    end
  end

  identities do
    identity(:per_minute, [:metric, :minute, :node, :tags_key])
  end
end
