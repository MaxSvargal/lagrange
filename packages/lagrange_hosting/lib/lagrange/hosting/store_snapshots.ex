defmodule Lagrange.Hosting.StoreSnapshots do
  @moduledoc """
  Capture, restore and retention of tenant stores, over the
  `Lagrange.Hosting.StoreSnapshot` ledger.

  The bytes are `Lagrange.Hosting.DataStore.capture/2` and `restore/3`; this
  module is the order the ledger and the bytes are written in, which is the
  whole of the safety argument:

    * **capture** -- row opened `:capturing`, then the dump, then the row
      completed. A crash anywhere leaves a row that is not restorable.
    * **restore** -- row read and refused unless `:completed`, the file checked
      against the recorded size and SHA-256, the CURRENT store captured
      (`:pre_restore`), and only then the overwrite, in one transaction. A
      restore to the wrong point is therefore itself undoable.
    * **retention** -- files deleted, then rows marked `:reaped`.

  ## Operating it

  Restore is operator-triggered, from the release:

      bin/<product> eval 'Lagrange.Hosting.StoreSnapshots.list("<environment id>") |> IO.inspect()'
      bin/<product> eval 'Lagrange.Hosting.StoreSnapshots.restore("<snapshot id>") |> IO.inspect()'

  `list/1` needs the repo; under `bin/<product> eval` start it first with
  `Application.ensure_all_started(:lagrange_hosting)`, or use `bin/<product> rpc` against the
  running node, which is the intended form.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.DataStore.Rewind
  alias Lagrange.Hosting.StoreSnapshot

  @typedoc "What `capture/2` is taking a snapshot of, and why."
  @type subject :: %{
          required(:environment_ref) => String.t(),
          required(:sandbox_ref) => String.t(),
          required(:credential) => Credentials.Credential.t(),
          optional(:deployment_ref) => String.t() | nil,
          optional(:reason) => :pre_migrate | :pre_restore | :manual
        }

  @doc """
  Captures the store `subject.credential` names and records it.

  `{:ok, row}` only when the row says `:completed`. On
  `{:error, {:snapshot, snapshot_id, message}}` the row says `:failed` (or, if
  even that write failed, still `:capturing`) and names why.
  """
  @spec capture(subject()) ::
          {:ok, Ash.Resource.record()} | {:error, {:snapshot, String.t() | nil, String.t()}}
  def capture(subject) do
    credential = subject.credential

    params = %{
      environment_ref: subject.environment_ref,
      sandbox_ref: subject.sandbox_ref,
      store: credential.database,
      deployment_ref: Map.get(subject, :deployment_ref),
      reason: Map.get(subject, :reason, :manual)
    }

    case Ash.create(StoreSnapshot, params, action: :begin, authorize?: false) do
      {:ok, row} ->
        dump(row, credential)

      {:error, error} ->
        {:error, {:snapshot, nil, "could not open the snapshot ledger row: #{describe(error)}"}}
    end
  end

  defp dump(row, credential) do
    path = StoreSnapshot.file(row)

    result =
      try do
        DataStore.capture(store(credential), path)
      rescue
        error -> {:error, Exception.message(error)}
      end

    case result do
      {:ok, %{size_bytes: size, sha256: sha, tools: tools}} ->
        row
        |> Ash.Changeset.for_update(
          :complete,
          %{path: path, size_bytes: size, sha256: sha, tools: tools},
          authorize?: false
        )
        |> Ash.update()
        |> case do
          {:ok, done} ->
            Logger.info(
              "snapshot #{done.id} of #{done.store} completed (#{size} bytes) at #{path}"
            )

            {:ok, done}

          {:error, error} ->
            # The file is whole but the ledger does not say so, so it is not
            # restorable; remove it rather than leave bytes nothing records.
            _ = File.rm(path)

            failed(
              row,
              "the dump finished but its completion was not recorded: #{describe(error)}"
            )
        end

      {:error, reason} ->
        failed(row, describe(reason))
    end
  end

  defp failed(row, message) do
    _ =
      row
      |> Ash.Changeset.for_update(:fail, %{failure: message}, authorize?: false)
      |> Ash.update()

    Logger.error("snapshot #{row.id} of #{row.store} did not complete: #{message}")
    {:error, {:snapshot, row.id, message}}
  end

  @doc """
  Puts a store back to snapshot `snapshot_id`.

  Restores into the store the snapshot was taken from, reached with its
  sandbox's current credential, unless `into: sandbox_id` names another sandbox
  of the same environment (a tier-3 publish replaces the sandbox), or
  `credential:` hands over the store's credential directly.

  Refused, with nothing written, unless the row is `:completed`, the file
  matches what the row recorded, and a `:pre_restore` capture of the store as
  it is now completed first.
  """
  @spec restore(String.t(), keyword()) ::
          {:ok, %{restored: Ash.Resource.record(), previous: Ash.Resource.record()}}
          | {:error, term()}
  def restore(snapshot_id, opts \\ []) do
    with {:ok, row} <- lookup(snapshot_id),
         :ok <- restorable(row),
         sandbox_ref = Keyword.get(opts, :into, row.sandbox_ref),
         {:ok, credential} <- credential(sandbox_ref, opts),
         {:ok, previous} <-
           capture(%{
             environment_ref: row.environment_ref,
             sandbox_ref: sandbox_ref,
             credential: credential,
             reason: :pre_restore
           }),
         :ok <-
           DataStore.restore(store(credential), StoreSnapshot.file(row), %{
             size_bytes: row.size_bytes,
             sha256: row.sha256
           }) do
      Logger.warning(
        "store #{credential.database} restored to snapshot #{row.id}; " <>
          "its state before the restore is snapshot #{previous.id}"
      )

      {:ok, %{restored: row, previous: previous}}
    end
  end

  @typedoc "A row of a rewound table changed since the snapshot."
  @type change :: %{
          table: String.t(),
          op: :insert | :update | :delete,
          key: map(),
          before: map() | nil,
          after: map() | nil
        }

  @doc """
  Puts the `tables:` of a store back to snapshot `snapshot_id` and leaves
  every other table as it is (`hosting/FR-1957`). `opts`: `tables:`,
  `credential:` and `hold:`, the environment whose writes the caller holds.

  Refused with `{:error, :not_held}` unless `hold:` is held, and with
  `{:error, :in_transaction}` inside a transaction of the platform repo
  (`hosting/FR-1959`). Each change has `before` as the snapshot holds the
  row and `after` as the live store held it.
  """
  @spec rewind(String.t(), keyword()) ::
          {:ok, %{changes: [change()], previous: Ash.Resource.record()}} | {:error, term()}
  def rewind(snapshot_id, opts) do
    started = System.monotonic_time()
    tables = Keyword.fetch!(opts, :tables)
    credential = Keyword.fetch!(opts, :credential)

    with :ok <- held(Keyword.fetch!(opts, :hold)),
         :ok <- outside_transaction(),
         {:ok, row} <- lookup(snapshot_id),
         :ok <- restorable(row),
         :ok <- DataStore.verify(StoreSnapshot.file(row), expected(row)),
         {:ok, keys} <- Rewind.primary_keys(store(credential), tables),
         {:ok, previous} <-
           capture(%{
             environment_ref: row.environment_ref,
             sandbox_ref: row.sandbox_ref,
             credential: credential,
             reason: :pre_restore
           }),
         {:ok, changes} <-
           Rewind.run(store(credential), StoreSnapshot.file(row), expected(row), row.id, keys) do
      report(row, credential, changes, previous, started)
      {:ok, %{changes: changes, previous: previous}}
    end
  end

  defp held(environment_ref) do
    if Lagrange.Hosting.WriteHold.held?(environment_ref), do: :ok, else: {:error, :not_held}
  end

  defp outside_transaction do
    if Lagrange.Resource.repo().in_transaction?(), do: {:error, :in_transaction}, else: :ok
  end

  defp expected(row), do: %{size_bytes: row.size_bytes, sha256: row.sha256}

  defp report(row, credential, changes, previous, started) do
    counts = Enum.frequencies_by(changes, &{&1.table, &1.op})

    :telemetry.execute(
      [:lagrange, :hosting, :rewind, :stop],
      %{duration: System.monotonic_time() - started, changes: length(changes)},
      %{snapshot_id: row.id, store: credential.database, counts: counts}
    )

    summary = Enum.map_join(counts, ", ", fn {{table, op}, n} -> "#{table} #{op} #{n}" end)

    Logger.warning(
      "store #{credential.database} rewound to snapshot #{row.id} (#{summary}); " <>
        "its state before the rewind is snapshot #{previous.id}"
    )
  end

  # `:credential` serves a store with no sandbox row: one provisioned by hand, or a test's.
  defp credential(sandbox_ref, opts) do
    case Keyword.fetch(opts, :credential) do
      {:ok, credential} -> {:ok, credential}
      :error -> Credentials.fetch(sandbox_ref)
    end
  end

  defp lookup(snapshot_id) do
    case Ash.get(StoreSnapshot, snapshot_id, action: :lookup, authorize?: false) do
      {:ok, row} -> {:ok, row}
      {:error, _} -> {:error, {:not_restorable, snapshot_id, "no such snapshot"}}
    end
  end

  defp restorable(%StoreSnapshot{state: :completed}), do: :ok

  defp restorable(%StoreSnapshot{id: id, state: state, failure: failure}) do
    {:error,
     {:not_restorable, id,
      "snapshot #{id} is #{state}, not completed: its capture never finished, so " <>
        "restoring it could replace a live store with a truncated one" <>
        if(failure, do: " (#{failure})", else: "")}}
  end

  @doc "An environment's snapshots, newest first."
  @spec list(String.t()) :: {:ok, [Ash.Resource.record()]} | {:error, term()}
  def list(environment_ref) do
    StoreSnapshot
    |> Ash.Query.for_read(:for_environment, %{environment_ref: environment_ref},
      authorize?: false
    )
    |> Ash.read()
  end

  @doc """
  Applies retention: reaps completed snapshots beyond `StoreSnapshot.depth/0`
  per environment, and captures that will never complete. Returns how many
  rows were reaped.
  """
  @spec reap() :: {:ok, %{reaped: non_neg_integer(), failed: non_neg_integer()}}
  def reap do
    depth = StoreSnapshot.depth()

    beyond =
      StoreSnapshot
      |> Ash.Query.for_read(:beyond_depth, %{depth: depth})
      |> platform_read!()

    stale =
      StoreSnapshot
      |> Ash.Query.for_read(:stale, %{stale_seconds: StoreSnapshot.stale_seconds()})
      |> platform_read!()

    results = Enum.map(beyond ++ stale, &reap_snapshot/1)

    {:ok,
     %{
       reaped: Enum.count(results, &(&1 == :ok)),
       failed: Enum.count(results, &(&1 != :ok))
     }}
  end

  @doc "Every snapshot whose file has not been reaped."
  @spec unreaped() :: [Ash.Resource.record()]
  def unreaped, do: StoreSnapshot |> Ash.Query.filter(state != :reaped) |> platform_read!()

  defp platform_read!(query), do: Ash.read!(query, authorize?: false)

  @doc "Deletes one snapshot's file, then marks its row `:reaped`."
  @spec reap_snapshot(Ash.Resource.record()) :: :ok | {:error, term()}
  def reap_snapshot(row) do
    path = StoreSnapshot.file(row)

    with :ok <- remove(path),
         :ok <- remove(path <> ".partial"),
         {:ok, _} <-
           row |> Ash.Changeset.for_update(:reap, %{}, authorize?: false) |> Ash.update() do
      :ok
    else
      error ->
        Logger.warning("snapshot #{row.id} could not be reaped: #{inspect(error)}")
        error
    end
  end

  defp remove(path) do
    case File.rm(path) do
      :ok -> :ok
      {:error, :enoent} -> :ok
      {:error, reason} -> {:error, {path, reason}}
    end
  end

  defp store(credential),
    do: %{role: credential.role, secret: credential.secret, database: credential.database}

  defp describe({:tool_failed, message}), do: message
  defp describe({:no_pg_tools, message}), do: message
  defp describe({:unreachable, message}), do: "store unreachable: #{message}"
  defp describe({kind, message}) when is_atom(kind) and is_binary(message), do: message
  defp describe(message) when is_binary(message), do: message
  defp describe(%{__exception__: true} = error), do: Exception.message(error)
  defp describe(other), do: inspect(other)
end
