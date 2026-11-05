defmodule Lagrange.Hosting.OrphanedStore do
  @moduledoc """
  The quarantine ledger between seeing a data store the registry cannot name and
  dropping it.

  ## The row is what makes the grace period real

  `Lagrange.Hosting.ReapStorage` never drops anything on the pass that finds it, so
  the delay before the drop has to outlive the process that saw it. In memory it
  resets on every deploy; in job args it dies with a failed job. `pg_database`
  records no creation time, and a relfilenode's mtime is not a fact the platform
  should destroy tenant data on.

  ## A settled row is never re-armed by `:observe`

  `:observe` writes only `last_seen_at` on conflict. A row that reached
  `:released` stays released even if the store loses its registry row again,
  until `Lagrange.Hosting.ReapStorage.prune/1` removes it and a later pass opens a
  fresh one with a fresh `first_seen_at`.

  Re-arming while keeping `first_seen_at` would make a released store
  immediately due; re-arming with a new `first_seen_at` would reset the clock on
  every pass. Ash has no expression-valued `upsert_fields`, so the branch that
  never destroys early wins. The cost is one retention window unreclaimed.

  ## No tenant, and no adoption

  The row names a database the registry cannot attribute. Like
  `Lagrange.Hosting.Reconcile`, it never invents an owner, so there is no tenant
  scope and no relationship to a sandbox.

  ## Only the six actions the contract names

  No `defaults([:read])` and no destroy action: every reader goes through
  `:outstanding` or `:due`, so "which rows may be dropped" has one definition.
  The prune, `Lagrange.Hosting.ReapStorage.prune/1`, deletes through `Lagrange.Resource.repo/0`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("hosting_orphaned_stores")
  end

  policies do
    # No tenant may read or write these rows, and there is no actor that may.
    # An orphan is by definition unattributable, so any policy that let some
    # tenant see one would be attributing it — the thing this whole change
    # refuses to do. The pass runs with `authorize?: false`.
    policy always() do
      forbid_if(always())
    end
  end

  # `Lagrange.Hosting` does not isolate on a
  # tenant. No resource in this domain carries a `tenant_id`; ownership is the
  # opaque `owner_ref` that the sandbox library defines and
  # `Lagrange.Hosting.Actor` supplies. This particular resource is not even owner-scoped -- it is
  # platform-only, `forbid_if(always())`, reached with `authorize?: false`.
  tenant_isolation do
    isolated?(false)

    reason(
      "platform-only sandbox bookkeeping: no tenant column, no owner_ref " <>
        "scoping, and every action forbidden to every actor -- reached only " <>
        "with authorize?: false"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    # The database/role name as the cluster holds it, never a sandbox id.
    # `Lagrange.Hosting.DataStore.identifier/1` is lossy — a uuid's dashes become
    # underscores and cannot be told from an id that contained them — so the
    # name is what is stored and what the drop is issued against.
    attribute :identifier, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)

      # `:database` is the usual pair — `do_create/1` makes a database and a
      # role together. `:role` is a login role with no database of its own: the
      # residue of a half-failed create or drop, and still a credential.
      #
      # A database with no role is deliberately absent. It grants nobody
      # anything, and it is reported by the inventory rather than ledgered, so
      # the set this table holds is exactly the set that may be dropped.
      constraints(one_of: [:database, :role])
    end

    attribute :first_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end

    attribute :last_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:outstanding)
      constraints(one_of: [:outstanding, :released, :reclaimed])
    end

    attribute(:reclaimed_at, :utc_datetime_usec, public?: true)

    # The last drop failure, kept on the row rather than only in the log so the
    # next operator to read the ledger learns why an orphan is still standing.
    attribute(:failure, :map, public?: true)
  end

  actions do
    create :observe do
      description("""
      Records a sighting of a store the registry cannot name, or moves the
      `last_seen_at` of the sighting already recorded. An upsert because the pass
      runs on a schedule and may run on two nodes at once: an orphan seen twelve
      times is one row, and the database decides which writer wins rather than a
      check-then-act that races.

      On conflict it writes `last_seen_at` and nothing else, so `first_seen_at` —
      the only thing the grace period is measured from — cannot be pushed forward
      by the passes that keep finding the same orphan, and a settled row cannot be
      re-armed into an immediately-due one.
      """)

      upsert?(true)
      upsert_identity(:unique_store)
      upsert_fields([:last_seen_at])

      accept([])

      argument :identifier, :string do
        allow_nil?(false)
      end

      argument :kind, :atom do
        allow_nil?(false)
        constraints(one_of: [:database, :role])
      end

      change(set_attribute(:identifier, arg(:identifier)))
      change(set_attribute(:kind, arg(:kind)))
      change(set_attribute(:last_seen_at, &DateTime.utc_now/0))
    end

    update :release do
      description("""
      Records that the store acquired a registry row after all, so it was never
      garbage. Released rather than deleted: a store that keeps being released
      names a provisioning window nobody has closed, and deleting the evidence is
      how that stays unnoticed.
      """)

      # ⚠️ Not atomic: this resource has no primary read action, which Ash's
      # atomic upgrade needs, so an atomic update fails with `MustBeAtomic` and
      # the drop succeeds while the ledger write does not.
      #
      # `defaults([:read])` would give "which rows may be dropped" a second,
      # unfiltered definition. The caller already holds the record it read.
      require_atomic?(false)

      accept([])
      change(set_attribute(:state, :released))
    end

    update :reclaim do
      description("""
      Records that the orphan's database and role were dropped. Written after the
      drop rather than before it, so a row that says `reclaimed` is a row whose
      store is actually gone.
      """)

      # Not atomic, for the reason recorded on `:release` above.
      require_atomic?(false)

      accept([])
      change(set_attribute(:state, :reclaimed))
      change(set_attribute(:reclaimed_at, &DateTime.utc_now/0))
    end

    update :fail_reclaim do
      description("""
      Records why a drop failed and leaves the orphan outstanding, so the next
      pass tries again rather than the failure being spent as if it were a
      reclamation.
      """)

      # Not atomic, for the reason recorded on `:release` above.
      require_atomic?(false)

      accept([])

      argument :failure, :map do
        allow_nil?(false)
      end

      change(set_attribute(:failure, arg(:failure)))
    end

    read :outstanding do
      description("""
      Every sighting not yet settled — what a pass compares the cluster against,
      and what an operator reads to see what reclamation is holding.
      """)

      filter(expr(state == :outstanding))
    end

    read :due do
      description("""
      Outstanding sightings older than the grace period, exclusive of the boundary
      the way `Lagrange.Hosting.Routing.AuthorizationRecord.:expired` is: age alone, never
      "still unnamed". Whether the registry names the store now is re-read on the
      pass that drops it, because this action's answer is about a row and the
      question is about the cluster.
      """)

      argument :grace_seconds, :integer do
        allow_nil?(false)
        constraints(min: 0)
      end

      filter(expr(state == :outstanding and first_seen_at < ago(^arg(:grace_seconds), :second)))
    end
  end

  identities do
    # ⚠️ No `pre_check_with` (see `Lagrange.Engine.Stage`): it breaks atomic
    # updates. The unique index enforces this, since a check-then-act races and
    # two nodes running this pass at once is the normal case.
    identity(:unique_store, [:identifier, :kind])
  end

  @doc """
  Records a sighting of `identifier`, retrying once if it loses the upsert race.

  ⚠️ The retry is here rather than at the caller, because the race is a property
  of the action and not of one pass.

  On PostgreSQL 17+ AshPostgres implements an upsert as a single `MERGE`, and
  `MERGE` is not an upsert primitive: PostgreSQL documents that it raises a
  unique violation when a concurrent transaction inserts the conflicting row,
  where `INSERT ... ON CONFLICT` takes the speculative-insertion lock and waits.
  Twelve concurrent `:observe` calls for one store fail with `has
  already been taken` on `hosting_orphaned_stores_unique_store_index` -- exactly
  the check-then-act the action's own description promises it is not.

  The global switch back to `ON CONFLICT` (`config :ash_postgres,
  upsert_with_merge?: false`) also fixes it, and is NOT ours to flip: it
  withdraws the `:upsert_action` metadata `Lagrange.Metering.ConsumptionRecord`
  reads to tell a first report from a collapsed duplicate.
  Three metering tests fail with `key :upsert_action not found` under it.

  So the loser of the race retries. The row exists by then, so the second
  attempt is an update, with nothing left to collide with.
  """
  @spec observe(String.t(), :database | :role) :: {:ok, Ash.Resource.record()} | {:error, term()}
  def observe(identifier, kind), do: observe(identifier, kind, 1)

  defp observe(identifier, kind, attempts_left) do
    case Ash.create(__MODULE__, %{identifier: identifier, kind: kind},
           action: :observe,
           authorize?: false
         ) do
      {:error, error} when attempts_left > 0 ->
        if lost_the_upsert_race?(error) do
          observe(identifier, kind, attempts_left - 1)
        else
          {:error, error}
        end

      result ->
        result
    end
  end

  defp lost_the_upsert_race?(%Ash.Error.Invalid{errors: errors}) do
    Enum.any?(errors, fn
      %Ash.Error.Changes.InvalidAttribute{message: message} ->
        message =~ "has already been taken"

      _other ->
        false
    end)
  end

  defp lost_the_upsert_race?(_other), do: false
end
