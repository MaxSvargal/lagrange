defmodule Lagrange.Hosting.StoreSnapshot do
  @moduledoc """
  The ledger of tenant-store captures.

  ## The row, not the file, is what a restore trusts

  A restore overwrites a live store, so it is permitted only against a row
  that says `:completed` -- written after `pg_dump` exited 0, the bytes were
  synced and the file renamed into place, and carrying the size and SHA-256
  the restore checks the file against before it writes anything. A capture
  that died leaves a `:capturing` row (or a `:failed` one, when the process
  lived long enough to say why), and neither is restorable. This is
  `Lagrange.Hosting.OrphanedStore`'s argument turned around: there a ledger gates
  a `DROP DATABASE`, here it gates the overwrite.

  ## Retention is a query, not a loop

  `:beyond_depth` is every completed capture with at least `depth` newer
  completed captures in the same environment -- the `newer_completed` aggregate,
  counted by the database. `Lagrange.Hosting.ReapStorage` reaps those and the
  `:stale` ones, deletes their files, and marks them `:reaped` rather than
  deleting the rows: a snapshot that existed and was reaped is history an
  operator investigating a bad publish needs, and the row is a few hundred
  bytes.

  ## No tenant, and no code interface

  Platform-only, like `OrphanedStore`: every action is forbidden to every actor
  and reached with `authorize?: false` from `Lagrange.Hosting.StoreSnapshots`,
  `Lagrange.Hosting.ReapStorage` and `Lagrange.Hosting.Workers.DeploymentWorker`. A tenant
  that could read these rows could learn the storage path of its own and other
  tenants' dumps; a tenant that could write one could mark a truncated dump
  restorable.

  ## Where the files are

  `root/0`, one directory per environment. On the production host that is its
  own loopback filesystem (the `storage` role), so a
  runaway capture fills the snapshot volume rather than the one the platform,
  the databases or the sandboxes write to.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  @default_depth 5
  @default_stale_seconds 6 * 3600

  postgres do
    table("hosting_store_snapshots")

    custom_indexes do
      # What `newer_completed` and `:for_environment` scan: one environment's
      # captures by state and age.
      index([:environment_ref, :state, :started_at])
    end
  end

  policies do
    # See the moduledoc: no actor may read or write a snapshot row.
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform-only sandbox bookkeeping: no tenant column, every action " <>
        "forbidden to every actor, reached only with authorize?: false"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    # The environment the store serves. Retention is counted per environment,
    # because that is the unit a publish targets and the unit whose history an
    # operator reads after a bad one.
    attribute :environment_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # The sandbox whose credential the capture used, and the database it read.
    # Both kept: the sandbox can be replaced by a tier-3 publish, and the store
    # name is what the restore compares against before it writes.
    attribute :sandbox_ref, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :store, :string do
      allow_nil?(false)
      public?(true)
    end

    # The publish that asked for it, when one did.
    attribute(:deployment_ref, :uuid, public?: true)

    attribute :reason, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:pre_migrate, :pre_restore, :manual])
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:capturing)
      constraints(one_of: [:capturing, :completed, :failed, :reaped])
    end

    attribute :started_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end

    attribute(:path, :string, public?: true)
    attribute(:size_bytes, :integer, public?: true)
    attribute(:sha256, :string, public?: true)
    attribute(:tools, :string, public?: true)
    attribute(:completed_at, :utc_datetime_usec, public?: true)
    attribute(:reaped_at, :utc_datetime_usec, public?: true)
    attribute(:failure, :string, public?: true)
  end

  actions do
    create :begin do
      description("""
      Opens the ledger row for a capture that is about to start. Written BEFORE
      `pg_dump` runs, so a capture that dies with its process still leaves a row
      saying it never completed (`sandbox/FR-228/S2`).
      """)

      accept([:environment_ref, :sandbox_ref, :store, :deployment_ref, :reason])
    end

    update :complete do
      description("""
      Records that the dump at `path` finished: its size, its SHA-256 and the
      client tools that wrote it. The only way a row becomes restorable, and
      written only after the file is synced and renamed into place.
      """)

      # Not atomic, for the reason `Lagrange.Hosting.OrphanedStore.:release`
      # records: there is no primary read action to re-read the row with.
      require_atomic?(false)
      accept([])

      argument(:path, :string, allow_nil?: false)
      argument(:size_bytes, :integer, allow_nil?: false)
      argument(:sha256, :string, allow_nil?: false)
      argument(:tools, :string, allow_nil?: false)

      validate(attribute_equals(:state, :capturing))
      change(set_attribute(:path, arg(:path)))
      change(set_attribute(:size_bytes, arg(:size_bytes)))
      change(set_attribute(:sha256, arg(:sha256)))
      change(set_attribute(:tools, arg(:tools)))
      change(set_attribute(:state, :completed))
      change(set_attribute(:completed_at, &DateTime.utc_now/0))
    end

    update :fail do
      description("""
      Records why a capture did not complete. The row stays, unrestorable, so
      the refusal that stopped a publish is readable next to the publish.
      """)

      require_atomic?(false)
      accept([])

      argument(:failure, :string, allow_nil?: false)

      validate(attribute_equals(:state, :capturing))
      change(set_attribute(:failure, arg(:failure)))
      change(set_attribute(:state, :failed))
    end

    update :reap do
      description("""
      Records that the capture's file was deleted by retention. Written after the
      delete, so a `reaped` row names a file that is actually gone.
      """)

      require_atomic?(false)
      accept([])
      change(set_attribute(:state, :reaped))
      change(set_attribute(:reaped_at, &DateTime.utc_now/0))
    end

    read :lookup do
      description("""
      One snapshot by id, in whatever state it is in -- a restore reads the row
      and refuses with the row's own state, so the refusal can say WHY.
      """)

      # Primary because the `newer_completed` aggregate resolves its rows
      # through the primary read; `Ash.get/3` filters it by the primary key.
      primary?(true)
    end

    read :for_environment do
      description("""
      An environment's captures, newest first: what an operator reads to choose
      a restore point after a bad publish.
      """)

      argument(:environment_ref, :uuid, allow_nil?: false)

      filter(expr(environment_ref == ^arg(:environment_ref)))
      prepare(build(sort: [started_at: :desc]))
    end

    read :beyond_depth do
      description("""
      Completed captures with at least `depth` newer completed captures in the
      same environment -- the ones retention reaps (`sandbox/FR-230`).
      """)

      argument :depth, :integer do
        allow_nil?(false)
        constraints(min: 1)
      end

      filter(expr(state == :completed and newer_completed >= ^arg(:depth)))
    end

    read :stale do
      description("""
      Captures that will never complete: failed ones, and ones still `capturing`
      long after any capture could still be running. Their partial files are
      reaped with them.
      """)

      argument :stale_seconds, :integer do
        allow_nil?(false)
        constraints(min: 0)
      end

      filter(
        expr(
          state == :failed or
            (state == :capturing and started_at < ago(^arg(:stale_seconds), :second))
        )
      )
    end
  end

  aggregates do
    # Completed captures of the same environment taken after this one. A
    # capture is `beyond_depth` once `depth` of these exist.
    count :newer_completed, __MODULE__ do
      public?(true)

      filter(
        expr(
          environment_ref == parent(environment_ref) and state == :completed and
            started_at > parent(started_at)
        )
      )
    end
  end

  @doc """
  How many completed captures each environment keeps.

  `config :lagrange_hosting, Lagrange.Hosting.StoreSnapshot, depth: n`; #{@default_depth} when
  unset. Readable here rather than implicit in the reaper.
  """
  @spec depth() :: pos_integer()
  def depth, do: Keyword.get(config(), :depth, @default_depth)

  @doc """
  Where capture files are written: `config :lagrange_hosting, Lagrange.Hosting.StoreSnapshot,
  root: path`. Required -- a snapshot with nowhere declared to go is a refusal,
  not a write into the release's working directory.
  """
  @spec root() :: String.t()
  def root, do: Keyword.fetch!(config(), :root)

  @doc "How long a `capturing` row may stand before retention treats it as dead."
  @spec stale_seconds() :: non_neg_integer()
  def stale_seconds, do: Keyword.get(config(), :stale_seconds, @default_stale_seconds)

  @doc "The file a snapshot row's capture is written to."
  @spec file(Ash.Resource.record()) :: String.t()
  def file(%__MODULE__{path: path}) when is_binary(path), do: path

  def file(%__MODULE__{environment_ref: env, id: id}),
    do: Path.join([root(), env, id <> ".dump"])

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
end
