defmodule Lagrange.Observability.Event do
  @moduledoc """
  One event record a source sent (`observability/FR-025`), kept once per
  source and event id for `Config.event_retention_days/0` by its time,
  read by kind and time (`FR-026`). Written by `Lagrange.Observability.Events`.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, AshOban]

  @doc "The time before which an event is pruned."
  @spec prune_cutoff() :: DateTime.t()
  def prune_cutoff,
    do:
      DateTime.add(
        DateTime.utc_now(),
        -Lagrange.Observability.Config.event_retention_days(),
        :day
      )

  postgres do
    table("observability_events")

    references do
      reference(:source, on_delete: :delete)
    end

    custom_indexes do
      index([:kind, :at], name: "observability_events_kind_at_index")
      index([:repo, :kind, :at], name: "observability_events_repo_kind_at_index")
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
    reason("a source's event, written under its token and read by operators only")
  end

  oban do
    scheduled_actions do
      schedule :prune, "47 3 * * *" do
        action(:prune_expired)
        queue(:observability)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Observability.Event.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :event_id, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :kind, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :estimated, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    attribute(:repo, :string, public?: true)
    attribute(:change, :string, public?: true)
    attribute(:task, :string, public?: true)
    attribute(:lane, :string, public?: true)
    attribute(:account, :string, public?: true)

    attribute :data, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :envelope, :map do
      description("The envelope as sent, without its `data`.")
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :seq, :integer do
      allow_nil?(false)
      public?(true)
    end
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
      description("Every event row; operators only.")
      primary?(true)
    end

    destroy :prune do
      description("Removes the events whose time is before `cutoff`.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(at < ^arg(:cutoff))))
    end

    action :prune_expired do
      description("Runs `:prune` at the event retention age; the `:prune` schedule calls it.")
      run(Lagrange.Resource.Actions.Prune)
    end
  end

  identities do
    identity(:once_per_event, [:source_id, :event_id])
  end
end
