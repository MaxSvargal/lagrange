defmodule Lagrange.Hosting.Beam.GatewaySample do
  @moduledoc """
  One five-minute reading of a gateway's sandbox slice: `memory.current`
  against `memory.max` (`deployment/FR-035`). Pruned after 15 days; the
  capacity view reads the last 14. Platform-only, like `Gateway`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, AshOban]

  @retention_days 15

  @doc "The time before which a reading is pruned."
  @spec prune_cutoff() :: DateTime.t()
  def prune_cutoff, do: DateTime.add(DateTime.utc_now(), -@retention_days, :day)

  postgres do
    table("hosting_beam_gateway_samples")

    references do
      reference(:gateway, on_delete: :delete)
    end

    custom_indexes do
      index([:gateway_id, :sampled_at], name: "hosting_beam_gateway_samples_gateway_time_index")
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

    reason(
      "platform-only gateway memory readings: no tenant column, and every " <>
        "action forbidden to every actor -- reached only with authorize?: false"
    )
  end

  oban do
    scheduled_actions do
      schedule :prune, "17 * * * *" do
        action(:prune_expired)
        queue(:hosting_reconcile)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Hosting.Beam.GatewaySample.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :sampled_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :current_bytes, :integer do
      allow_nil?(false)
      public?(true)
    end

    attribute :cap_bytes, :integer do
      allow_nil?(false)
      public?(true)
    end
  end

  relationships do
    belongs_to :gateway, Lagrange.Hosting.Beam.Gateway do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every gateway memory reading. Platform-only, as `Gateway` is.")
      pagination(keyset?: true, offset?: true, countable: true, required?: false)
    end

    read :since do
      description("One gateway's readings taken at or after `since`.")

      argument(:gateway_id, :uuid, allow_nil?: false)
      argument(:since, :utc_datetime_usec, allow_nil?: false)

      filter(expr(gateway_id == ^arg(:gateway_id) and sampled_at >= ^arg(:since)))
    end

    create :record do
      description("Records one reading of a gateway's sandbox slice, stamped now.")

      argument(:gateway_id, :uuid, allow_nil?: false)
      argument(:current_bytes, :integer, allow_nil?: false)
      argument(:cap_bytes, :integer, allow_nil?: false)

      change(set_attribute(:gateway_id, arg(:gateway_id)))
      change(set_attribute(:current_bytes, arg(:current_bytes)))
      change(set_attribute(:cap_bytes, arg(:cap_bytes)))
      change(set_attribute(:sampled_at, &DateTime.utc_now/0))
    end

    destroy :prune do
      description("Removes the readings taken before `before`.")

      argument :before, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(sampled_at < ^arg(:before))))
    end

    action :prune_expired do
      description("Runs `:prune` at the retention age; the `:prune` schedule calls it.")

      run(Lagrange.Resource.Actions.Prune)
    end
  end
end
