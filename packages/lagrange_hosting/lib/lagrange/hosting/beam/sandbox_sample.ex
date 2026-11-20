defmodule Lagrange.Hosting.Beam.SandboxSample do
  @moduledoc """
  One reading of the memory a sandbox's scope used since the last reading,
  kept against its environment (`sandbox/FR-287`), or against its template's
  key for a sandbox with none (`sandbox/FR-322`). Pruned after 15 days;
  `Lagrange.Hosting.Beam.Placements` reserves from the last seven. Platform-only,
  like `Gateway`.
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
    table("hosting_beam_sandbox_samples")

    custom_indexes do
      index([:environment_id, :sampled_at],
        name: "hosting_beam_sandbox_samples_environment_time_index"
      )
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
      "platform-only sandbox memory readings: no tenant column, and every " <>
        "action forbidden to every actor -- reached only with authorize?: false"
    )
  end

  oban do
    scheduled_actions do
      schedule :prune, "37 * * * *" do
        action(:prune_expired)
        queue(:hosting_reconcile)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Hosting.Beam.SandboxSample.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :environment_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :peak_bytes, :integer do
      allow_nil?(false)
      public?(true)
    end

    attribute :sampled_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every sandbox memory reading. Platform-only, as `Gateway` is.")
      pagination(keyset?: true, offset?: true, countable: true, required?: false)
    end

    read :since do
      description("One environment's readings taken at or after `since`.")

      argument(:environment_id, :uuid, allow_nil?: false)
      argument(:since, :utc_datetime_usec, allow_nil?: false)

      filter(expr(environment_id == ^arg(:environment_id) and sampled_at >= ^arg(:since)))
    end

    create :record do
      description("Records one environment's sandbox peak, stamped now.")

      argument(:environment_id, :uuid, allow_nil?: false)
      argument(:peak_bytes, :integer, allow_nil?: false)

      change(set_attribute(:environment_id, arg(:environment_id)))
      change(set_attribute(:peak_bytes, arg(:peak_bytes)))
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
