defmodule Lagrange.Hosting.ReapStorage do
  @moduledoc """
  Makes the sandbox cluster's storage agree with the registry, in both
  directions. `Lagrange.Hosting.Reconcile`'s sibling: compares the sandbox
  cluster's own catalog, not a mechanism's `list_running/0`, to the registry.

  | Direction | What is done |
  |---|---|
  | Cluster holds a store the registry cannot name | Recorded, and dropped only after a grace period it survives |
  | Registry names a sandbox whose store is gone | **Reported only**: the missing store is evidence |

  ## ⚠️ What makes a store eligible to be dropped

  All of these, re-evaluated on the pass that drops:

  1. The name came from `pg_database`/`pg_roles` on the **sandbox** cluster
     (`config :lagrange_hosting, :sandbox_database`, never `Lagrange.Resource.repo/0`) and passed
     `Lagrange.Hosting.DataStore.validate_identifier/1`.
  2. No registry row claims it (see the claim set below).
  3. A ledger row for `(identifier, kind)` is `:outstanding` and was first seen
     longer than the grace period ago; nothing is dropped on the pass that finds it.
  4. Reclamation is enabled; `reclaim?/0` accepts only the boolean `true`.
  5. The registry is not empty while the cluster holds stores.

  A store meeting 1–3 but not 4 or 5 is still recorded and reported.

  ## The claim set

  `Lagrange.Hosting.Provision` writes the registry row before the database and sets
  `data_store_ref` only at `:complete`, so the claim set also carries
  `Lagrange.Hosting.DataStore.identifier/1` of each record's `id`, plus
  `SandboxCredential`'s `role_name` and `data_store_ref`, and each identifier an
  extension's `data_store_claims/0` returns. Records in **every**
  state are consulted: a state disagreement is not licence to destroy data.

  A registry returning zero records while the cluster holds stores (wrong
  database, restored empty, mid-migration) refuses reclamation, records the
  sighting, and says why. A registry restored from an older backup is defended
  only by the grace period; set it in days.

  ## Roles and databases are separate kinds

  A database with its role is reclaimed as one `:database`. A login role with no
  database is still a credential, so it is its own kind on the same grace
  period. A database with no role grants nothing: it is reported, never ledgered.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :hosting_reconcile, max_attempts: 3

  import Ecto.Query, only: [from: 2]

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.OrphanedStore
  alias Lagrange.Hosting.SandboxCredential
  alias Lagrange.Hosting.SandboxRecord

  # Days, not hours. The grace period is the only thing standing between "this
  # database is unrecorded" and "this database is garbage", and its job is to be
  # longer than the time it takes a person to notice a lost registry row.
  @default_grace_seconds 7 * 24 * 60 * 60

  # How long a settled ledger row is kept. It is the audit trail for a drop, and
  # it is also what re-arms a released store: see `Lagrange.Hosting.OrphanedStore`
  # on why `:observe` cannot do that itself.
  @default_retention_days 30

  @typedoc "What the cluster holds, what the registry holds, and the difference both ways."
  @type report :: %{
          cluster: %{databases: [String.t()], roles: [String.t()]},
          claimed: [String.t()],
          orphan_databases: [String.t()],
          orphan_roles: [String.t()],
          databases_without_role: [String.t()],
          missing_stores: [%{sandbox_id: String.t(), data_store_ref: String.t()}],
          registry_records: non_neg_integer()
        }

  @doc """
  What the cluster holds, what the registry holds, and the set difference in both
  directions.

  Reads only. Callable while reclamation is disabled, which is the point: an
  operator decides whether the first destructive run is safe by reading this,
  rather than by discovering the set and destroying it in the same minute.

  `claims:` replaces the extensions' claims, so a test can name its own.
  """
  @spec inventory(keyword()) :: {:ok, report()} | {:error, term()}
  def inventory(opts \\ []) do
    claims = Keyword.get_lazy(opts, :claims, &extension_claims/0)

    with {:ok, cluster} <- DataStore.inventory(),
         {:ok, registry} <- registry_claims(claims) do
      databases = MapSet.new(cluster.databases)
      roles = MapSet.new(cluster.roles)

      unclaimed = fn set -> MapSet.difference(set, registry.claimed) end

      {:ok,
       %{
         cluster: cluster,
         claimed: registry.claimed |> MapSet.to_list() |> Enum.sort(),
         # A database with its role: the shape `create/2` produces, and the only
         # shape a whole data store has.
         orphan_databases: sorted(unclaimed.(MapSet.intersection(databases, roles))),
         # A login role with no database of its own. Still a credential.
         orphan_roles: sorted(unclaimed.(MapSet.difference(roles, databases))),
         # Reported, never reclaimed. See the moduledoc.
         databases_without_role: sorted(unclaimed.(MapSet.difference(databases, roles))),
         missing_stores: missing_stores(registry.records, databases),
         registry_records: length(registry.records)
       }}
    end
  end

  @doc """
  One reconciliation pass.

  Returns counts: `observed` is sightings recorded or refreshed, `released` is
  ledger rows settled without a drop, `reclaimed` is stores dropped, `failed` is
  drops that failed and left their orphan outstanding, `withheld` is orphans that
  were due and were not dropped — with `withheld_reason` saying which of the
  gates in the moduledoc held them — and `outstanding` is the ledger rows still
  open when the pass ends (`deployment/FR-092`).

  Options `:grace_seconds` and `:reclaim?` override the configuration, so a test
  can exercise reclamation without a deployment ever being able to reach it by
  accident.
  """
  @spec reap_storage(keyword()) :: {:ok, map()} | {:error, term()}
  def reap_storage(opts \\ []) do
    grace = Keyword.get_lazy(opts, :grace_seconds, &grace_seconds/0)
    enabled? = Keyword.get_lazy(opts, :reclaim?, &reclaim?/0)

    with {:ok, report} <- inventory(Keyword.take(opts, [:claims])) do
      observed = observe(report)
      released = settle(report)
      reclamation = reclaim(report, grace, enabled?)

      counts =
        Map.merge(reclamation, %{
          observed: observed,
          released: released,
          outstanding: outstanding(),
          missing_stores: length(report.missing_stores),
          databases_without_role: length(report.databases_without_role)
        })

      Logger.info(
        "storage reap pass: #{counts.reclaimed} reclaimed, #{counts.outstanding} outstanding, " <>
          "#{counts.failed} failed, #{counts.withheld} withheld, #{counts.released} released, " <>
          "#{counts.missing_stores} missing"
      )

      :telemetry.execute([:lagrange, :hosting, :storage, :reaped], counts, %{
        grace_seconds: grace,
        reclaim?: enabled?
      })

      {:ok, counts}
    end
  end

  defp outstanding do
    OrphanedStore
    |> Ash.Query.for_read(:outstanding)
    |> Ash.count!(authorize?: false)
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    # Snapshot retention rides this sweep rather than a second scheduler, and
    # runs FIRST and unconditionally: it reads only the
    # platform database and the snapshot directory, so a tenant cluster that
    # is unreachable -- which fails the pass below -- is no reason to let
    # snapshots pile up on a volume that stops publishes when it fills.
    {:ok, _snapshots} = Lagrange.Hosting.StoreSnapshots.reap()

    with {:ok, counts} <- reap_storage() do
      _ = prune(args["retention_days"] || retention_days())
      {:ok, counts}
    end
  end

  @doc """
  Removes settled ledger rows past the retention window, and answers how many.

  The delete and the count that grades it are built from `settled_past/1`, so the
  window has one definition rather than each describing expiry in its own words.

  ⚠️ Outstanding rows are never pruned however old they are. An outstanding row
  is a `first_seen_at` the grace period is still being measured from, and
  deleting one restarts that clock.
  """
  @spec prune(pos_integer()) :: non_neg_integer()
  def prune(days \\ nil) do
    {count, _} = Lagrange.Resource.repo().delete_all(settled_past(days || retention_days()))
    count
  end

  @doc "Settled ledger rows past the retention window. Exposed so a test can count them."
  @spec settled_count(pos_integer()) :: non_neg_integer()
  def settled_count(days \\ nil) do
    Lagrange.Resource.repo().aggregate(settled_past(days || retention_days()), :count)
  end

  defp settled_past(days) do
    cutoff = DateTime.add(DateTime.utc_now(), -days * 24 * 60 * 60, :second)

    from(r in "hosting_orphaned_stores",
      where: r.state in ^["released", "reclaimed"] and r.last_seen_at < ^cutoff
    )
  end

  @doc "The configured grace period, in seconds."
  @spec grace_seconds() :: non_neg_integer()
  def grace_seconds, do: config()[:grace_seconds] || @default_grace_seconds

  @doc "The configured retention window for settled ledger rows, in days."
  @spec retention_days() :: pos_integer()
  def retention_days, do: config()[:retention_days] || @default_retention_days

  @doc """
  Whether an operator has turned reclamation on.

  ⚠️ Compared against the boolean `true` rather than tested for truthiness. The
  switch is read from configuration that an environment variable feeds, and the
  string `"false"` is truthy — a deployment that meant to disable this and typed
  the value rather than the comparison would enable it instead. Anything that is
  not exactly `true` leaves the pass read-only.
  """
  @spec reclaim?() :: boolean()
  def reclaim?, do: config()[:reclaim?] == true

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])

  # -- discovery --------------------------------------------------------------

  defp observe(report) do
    kinds =
      Enum.map(report.orphan_databases, &{&1, :database}) ++
        Enum.map(report.orphan_roles, &{&1, :role})

    Enum.count(kinds, fn {identifier, kind} ->
      case OrphanedStore.observe(identifier, kind) do
        {:ok, _} ->
          true

        {:error, error} ->
          Logger.error("could not record orphaned store #{identifier}: #{inspect(error)}")
          false
      end
    end)
  end

  # An outstanding row settles without a drop in two cases, and neither of them
  # is "we destroyed it":
  #
  #   * the registry names the store after all -- it was never garbage, and the
  #     release is kept rather than deleted so that a store which keeps being
  #     released names a provisioning window nobody has closed;
  #   * the store is not on the cluster -- something else removed it, and
  #     this row has nothing left to guard.
  defp settle(report) do
    claimed = report.claimed
    databases = report.cluster.databases
    roles = report.cluster.roles

    # Both conditions are in the query, so only the rows to release are read.
    OrphanedStore
    |> Ash.Query.for_read(:outstanding)
    |> Ash.Query.filter(
      identifier in ^claimed or
        (kind == :database and identifier not in ^databases) or
        (kind == :role and identifier not in ^roles)
    )
    |> Ash.read!(authorize?: false)
    |> Enum.count(fn row ->
      case Ash.update(row, %{}, action: :release, authorize?: false) do
        {:ok, _} ->
          true

        {:error, error} ->
          Logger.error("could not release orphaned store #{row.identifier}: #{inspect(error)}")
          false
      end
    end)
  end

  # -- reclamation ------------------------------------------------------------

  defp reclaim(report, grace, enabled?) do
    # Recomputed from *this* pass's inventory rather than trusted from the row.
    # The ledger says how long the store has been unnamed; whether it is still
    # unnamed is a question about the cluster and the registry right now.
    orphan_databases = report.orphan_databases
    orphan_roles = report.orphan_roles

    due =
      OrphanedStore
      |> Ash.Query.for_read(:due, %{grace_seconds: grace})
      |> Ash.Query.filter(
        (kind == :database and identifier in ^orphan_databases) or
          (kind == :role and identifier in ^orphan_roles)
      )
      |> Ash.read!(authorize?: false)

    case withhold_reason(report, enabled?) do
      nil ->
        Enum.reduce(due, %{reclaimed: 0, failed: 0, withheld: 0, withheld_reason: nil}, &drop/2)

      reason ->
        if due != [] do
          Logger.warning(
            "sandbox storage reclamation withheld for #{length(due)} due orphan(s): #{reason}"
          )
        end

        %{reclaimed: 0, failed: 0, withheld: length(due), withheld_reason: reason}
    end
  end

  defp withhold_reason(_report, false), do: :not_enabled

  defp withhold_reason(report, true) do
    candidates =
      length(report.orphan_databases) + length(report.orphan_roles) +
        length(report.databases_without_role)

    if report.registry_records == 0 and candidates > 0 do
      :registry_empty
    end
  end

  defp drop(row, acc) do
    # Attribution is left empty on purpose. `DataStore`'s audit records
    # `owner_ref: "unattributed"` for exactly this case, which says "we do not
    # know" -- a fabricated owner would attribute a tenant's destroyed database
    # to whoever the pass happened to guess.
    case DataStore.drop_by_identifier(row.identifier) do
      :ok ->
        settle_reclaimed(row, acc)

      {:error, reason} ->
        Logger.warning("could not reclaim #{row.identifier}: #{inspect(reason)}")

        # Recorded against the orphan and left outstanding, so the next pass
        # tries again. Not `with`, and not a raise: one store that cannot be
        # dropped must not strand every store after it in the list.
        _ =
          Ash.update(row, %{failure: %{"reason" => inspect(reason), "at" => DateTime.utc_now()}},
            action: :fail_reclaim,
            authorize?: false
          )

        %{acc | failed: acc.failed + 1}
    end
  end

  defp settle_reclaimed(row, acc) do
    case Ash.update(row, %{}, action: :reclaim, authorize?: false) do
      {:ok, _} ->
        %{acc | reclaimed: acc.reclaimed + 1}

      {:error, error} ->
        # The store is gone and the ledger could not be told. Counted as
        # reclaimed because it was: the row is stale, the database is not.
        Logger.error("reclaimed #{row.identifier} but could not record it: #{inspect(error)}")
        %{acc | reclaimed: acc.reclaimed + 1}
    end
  end

  # -- the registry side ------------------------------------------------------

  # ⚠️ Returns `{:error, _}` rather than raising, and the caller aborts the whole
  # pass: an unreadable registry is not evidence its sandboxes are gone, and
  # acting on the empty answer would drop every database on the cluster.
  #
  # The two reads are whole tables on purpose, not an in-memory filter waiting
  # to be pushed down: every record and every credential claims a name, and the
  # name a record claims first is derived from its id in Elixir
  # (`DataStore.identifier/1`), so there is no row the query could leave out.
  # What can be left out is columns, and is.
  defp extension_claims, do: Lagrange.Platform.Application.gathered(:data_store_claims)

  defp registry_claims(claims) do
    records =
      SandboxRecord
      |> Ash.Query.select([:id, :data_store_ref])
      |> Ash.read!(authorize?: false)

    credentials =
      SandboxCredential
      |> Ash.Query.select([:role_name, :data_store_ref])
      |> Ash.read!(authorize?: false)

    claimed =
      Enum.reduce(records, MapSet.new(), fn record, acc ->
        acc
        # Derived from the id, which is what names the database before the
        # record admits to it. See the moduledoc.
        |> MapSet.put(DataStore.identifier(record.id))
        |> put_name(record.data_store_ref)
      end)

    claimed =
      Enum.reduce(credentials, claimed, fn credential, acc ->
        acc
        |> put_name(credential.role_name)
        |> put_name(credential.data_store_ref)
      end)

    {:ok, %{records: records, claimed: Enum.reduce(claims, claimed, &put_name(&2, &1))}}
  rescue
    error ->
      Logger.error(
        "cannot read the sandbox registry: #{inspect(error)}. " <>
          "No storage reclaimed -- an unreadable registry is not an empty one."
      )

      {:error, {:registry_unreadable, error}}
  end

  defp put_name(set, nil), do: set
  defp put_name(set, name) when is_binary(name), do: MapSet.put(set, name)

  # The other direction. Reported, never acted on: the missing store is the
  # symptom, and destroying the sandbox would destroy the evidence.
  #
  # Records with no `data_store_ref` are excluded rather than reported. A record
  # mid-provision legitimately has no store yet, and reporting those would fill
  # the report with every provision in flight.
  defp missing_stores(records, databases) do
    for %{data_store_ref: ref} = record <- records,
        is_binary(ref),
        not MapSet.member?(databases, ref),
        do: %{sandbox_id: record.id, data_store_ref: ref}
  end

  defp sorted(set), do: set |> MapSet.to_list() |> Enum.sort()
end
