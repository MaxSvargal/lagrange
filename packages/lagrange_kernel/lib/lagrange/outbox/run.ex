defmodule Lagrange.Outbox.Run do
  @moduledoc """
  One recorded run of a declared effect (`platform/FR-021`): unique per
  effect and key, written in the transaction of the action that recorded it.
  Done runs are pruned after `config :lagrange_kernel, Lagrange.Outbox, retention_days:`
  days, 30 by default (`platform/FR-026`); discarded runs stay until an
  operator acts on them.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Outbox,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, AshOban]

  @states [:pending, :retrying, :done, :discarded]
  @retention_days 30

  @doc "The completion time before which a done run is pruned."
  @spec prune_cutoff() :: DateTime.t()
  def prune_cutoff do
    days =
      Lagrange.Config.get_env(:lagrange_kernel, Lagrange.Outbox, [])[:retention_days] ||
        @retention_days

    DateTime.add(DateTime.utc_now(), -days * 24 * 60 * 60, :second)
  end

  postgres do
    table("effect_runs")

    custom_indexes do
      index([:state, :inserted_at], name: "effect_runs_state_inserted_at_index")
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
    reason("platform plumbing read by operators and the effects worker, never by a tenant")
  end

  tenant_content do
    key(:tenant_id)
    kept("platform/FR-021: names an effect and a key; done runs are pruned after 30 days")
    unowned_rows("an effect of a platform action names no organization")
  end

  oban do
    scheduled_actions do
      schedule :prune, "53 3 * * *" do
        action(:prune_expired)
        queue(:effects)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Effects.Run.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :effect, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:pending)
      constraints(one_of: @states)
    end

    attribute :attempts, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    attribute(:last_error, :string, public?: true)

    attribute :resource, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :action, :string do
      allow_nil?(false)
      public?(true)
      default("enqueue")
    end

    attribute(:tenant_id, :uuid, public?: true)

    attribute :payload, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute(:completed_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      description("Every run; operators and the worker only.")
      primary?(true)
      pagination(offset?: true, keyset?: true, required?: false, countable: true)
    end

    create :record do
      description("""
      Records a run, or skips one whose effect and key already have a run;
      a skipped record carries `upsert_skipped` metadata.
      """)

      accept([:effect, :key, :resource, :action, :tenant_id, :payload])
      upsert?(true)
      upsert_identity(:one_run_per_key)
      upsert_fields([:updated_at])
      upsert_condition(expr(false))
    end

    update :attempted do
      description(
        "Counts one attempt: done on success, else retrying or discarded with its error."
      )

      accept([])
      require_atomic?(false)

      argument :outcome, :atom do
        allow_nil?(false)
        constraints(one_of: [:done, :retrying, :discarded])
      end

      argument(:error, :string)

      change(atomic_update(:attempts, expr(attempts + 1)))
      change(set_attribute(:state, arg(:outcome)))
      change(set_attribute(:last_error, arg(:error)), where: present(:error))

      change(set_attribute(:completed_at, &DateTime.utc_now/0),
        where: argument_equals(:outcome, :done)
      )
    end

    update :retry do
      description("An operator's retry: the run is pending again, its attempt count kept.")
      accept([])
      require_atomic?(false)
      change(set_attribute(:state, :pending))
      change(Lagrange.Outbox.Changes.EnqueueAttempt)
    end

    update :discard do
      description("An operator's discard: the run is not attempted again.")
      accept([])
      change(set_attribute(:state, :discarded))
    end

    destroy :prune do
      description("Removes the done runs completed before `cutoff`.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(state == :done and completed_at < ^arg(:cutoff))))
    end

    action :prune_expired do
      description(
        "Runs `:prune` at the configured retention age; the `:prune` schedule calls it."
      )

      run(Lagrange.Resource.Actions.Prune)
    end
  end

  identities do
    # Unique per tenant; a platform entry (no tenant) stays unique by effect
    # and key (`platform/FR-126`).
    identity(:one_run_per_key, [:tenant_id, :effect, :key], nils_distinct?: false)
  end
end
