defmodule Lagrange.Outbox.SignalReceipt do
  @moduledoc """
  That a durable signal listener took effect for one signal
  (`platform/FR-121`): unique per signal id and listener, inserted in the
  listener's own transaction by `Lagrange.Outbox.Listener`, so a job that
  runs twice finds it and writes nothing. Receipts are pruned after the
  outbox retention, `config :lagrange_kernel, Lagrange.Outbox,
  retention_days:`, 30 days by default.
  """
  use Ash.Resource,
    domain: Lagrange.Outbox,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, AshOban]

  postgres do
    table("signal_receipts")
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
    reason("platform plumbing written and read by the listener wrapper, never by a tenant")
  end

  tenant_content do
    key(:tenant_id)
    kept("platform/FR-121: names a signal and a listener; pruned after the outbox retention")
    unowned_rows("a signal of a platform action names no organization")
  end

  oban do
    scheduled_actions do
      schedule :prune, "57 3 * * *" do
        action(:prune_expired)
        queue(:effects)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Outbox.SignalReceipt.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :signal_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :listener, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute(:tenant_id, :uuid, public?: true)

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      description("Every receipt; operators and the listener wrapper only.")
      primary?(true)
      pagination(offset?: true, keyset?: true, required?: false, countable: true)
    end

    create :record do
      description("Records that `listener` took effect for the signal `signal_id`.")
      accept([:signal_id, :listener, :tenant_id])
    end

    destroy :prune do
      description("Removes the receipts recorded before `cutoff`.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&Lagrange.Outbox.Run.prune_cutoff/0)
      end

      change(filter(expr(inserted_at < ^arg(:cutoff))))
    end

    action :prune_expired do
      description("Runs `:prune` at the outbox retention age; the `:prune` schedule calls it.")

      run(Lagrange.Resource.Actions.Prune)
    end
  end

  identities do
    identity(:one_receipt_per_listener, [:signal_id, :listener])
  end
end
