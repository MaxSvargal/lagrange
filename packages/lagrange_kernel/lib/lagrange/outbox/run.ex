defmodule Lagrange.Outbox.Run do
  @moduledoc """
  The receipt of a declared effect (`platform/FR-021`, `platform/FR-152`):
  one per tenant, effect and key, written in the transaction of the action
  that recorded it, and done once an attempt succeeds. Its `RunEffect` job
  holds the attempts; `state`, `attempts` and `last_error` read the job.
  Done receipts are pruned after `config :lagrange_kernel, Lagrange.Outbox,
  retention_days:` days, 30 by default (`platform/FR-026`); receipts not
  done stay until an operator acts on them.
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

  @doc "The completion time before which a done receipt is pruned."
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
      index([:done_at], name: "effect_runs_done_at_index")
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
    kept("platform/FR-021: names an effect and a key; done receipts are pruned after 30 days")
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

    attribute(:done_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  calculations do
    calculate :state,
              :atom,
              expr(
                fragment(
                  "CASE WHEN ? IS NOT NULL THEN 'done' ELSE COALESCE((SELECT CASE j.state::text WHEN 'retryable' THEN 'retrying' WHEN 'completed' THEN 'done' WHEN 'discarded' THEN 'discarded' WHEN 'cancelled' THEN 'discarded' ELSE 'pending' END FROM oban_jobs j WHERE j.worker = 'Lagrange.Outbox.Workers.RunEffect' AND (j.args @> jsonb_build_object('receipt_id', ?::text) OR j.args @> jsonb_build_object('run_id', ?::text)) ORDER BY j.id DESC LIMIT 1), 'discarded') END",
                  done_at,
                  id,
                  id
                )
              ) do
      description(
        "The latest job's state in the receipt's terms; a receipt whose job is gone is discarded."
      )

      constraints(one_of: @states)
      public?(true)
    end

    calculate :attempts,
              :integer,
              expr(
                fragment(
                  "COALESCE((SELECT j.attempt FROM oban_jobs j WHERE j.worker = 'Lagrange.Outbox.Workers.RunEffect' AND (j.args @> jsonb_build_object('receipt_id', ?::text) OR j.args @> jsonb_build_object('run_id', ?::text)) ORDER BY j.id DESC LIMIT 1), 0)",
                  id,
                  id
                )
              ) do
      description("The latest job's attempt count.")
      public?(true)
    end

    calculate :last_error,
              :string,
              expr(
                fragment(
                  "(SELECT j.errors[array_length(j.errors, 1)] ->> 'error' FROM oban_jobs j WHERE j.worker = 'Lagrange.Outbox.Workers.RunEffect' AND (j.args @> jsonb_build_object('receipt_id', ?::text) OR j.args @> jsonb_build_object('run_id', ?::text)) ORDER BY j.id DESC LIMIT 1)",
                  id,
                  id
                )
              ) do
      description("The latest job's last recorded error.")
      public?(true)
    end
  end

  actions do
    read :read do
      description("Every receipt; operators and the worker only.")
      primary?(true)
      pagination(offset?: true, keyset?: true, required?: false, countable: true)
    end

    create :record do
      description("""
      Records a receipt, or skips one whose tenant, effect and key already
      have one; a skipped record carries `upsert_skipped` metadata.
      """)

      accept([:effect, :key, :resource, :action, :tenant_id, :payload])
      upsert?(true)
      upsert_identity(:one_run_per_key)
      upsert_fields([:updated_at])
      upsert_condition(expr(false))
    end

    update :done do
      description("Marks the receipt done; the job that ran the effect calls it.")
      accept([])
      require_atomic?(false)
      change(set_attribute(:done_at, &DateTime.utc_now/0))
    end

    update :retry do
      description("An operator's retry of the receipt's effect.")
      accept([])
      require_atomic?(false)
      change({Lagrange.Outbox.Changes.ActOnJob, act: :retry})
    end

    update :discard do
      description("An operator's discard of the receipt's effect.")
      accept([])
      require_atomic?(false)
      change({Lagrange.Outbox.Changes.ActOnJob, act: :discard})
    end

    destroy :prune do
      description("Removes the receipts done before `cutoff`.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(not is_nil(done_at) and done_at < ^arg(:cutoff))))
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
