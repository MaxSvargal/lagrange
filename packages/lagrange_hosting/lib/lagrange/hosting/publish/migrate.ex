defmodule Lagrange.Hosting.Publish.Migrate do
  @moduledoc """
  The migrate phase of a publish: capture the store, redact what may not be
  applied, record it as debt, and apply the rest.

  A function of the run map, answering `{:ok, run}` or `{:error, {phase,
  output}}` as every phase does, plus `{:error, {phase, output}, run}` when
  migrations may already have been applied; see
  `Lagrange.Hosting.Workers.DeploymentWorker` for the walk.
  """

  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.Schema
  alias Lagrange.Hosting.Deployment.Transitions
  alias Lagrange.Hosting.PendingContraction
  alias Lagrange.Platform.MigrationClassifier
  alias Lagrange.Hosting.Publish.Phases
  alias Lagrange.Hosting.Publish.Redaction
  alias Lagrange.Hosting.StoreSnapshots
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Workspace.Session

  @doc """
  The migrate phase of one run.

  Public so the snapshot gate in front of it is a decision something can
  call, which is what lets the deployment tests grade
  it.
  """
  @spec migrate(map()) ::
          {:ok, map()}
          | {:error, {:migrate, String.t()}}
          | {:error, {:migrate, String.t()}, map()}
  def migrate(run) do
    # ⚠️ The credential moves onto the record only here, as it always did:
    # `unwind/1` reads its presence as "migrations may have run", and with
    # `before` still empty a build failure would otherwise unwind them all.
    credential = run.credential

    with {:ok, _snapshot} <- snapshot(run, credential),
         before = Credentials.applied_versions(credential),
         :ok <- withhold(run),
         :ok <- rechecked_out(run) do
      applying(%{run | before: before, record: Map.put(run.record, :credential, credential)})
    else
      {:error, {:snapshot, snapshot_id, message}} ->
        {:error,
         {:migrate,
          "no migration was applied: the pre-migration snapshot " <>
            "#{snapshot_id || "(not recorded)"} of the store did not complete -- #{message}"}}

      {:error, reason} ->
        {:error, {:migrate, Transitions.describe(reason)}}
    end
  end

  # ⚠️ Ecto rolls back only the migration that failed, so the failure carries
  # the run that knows `before`: the walk's own copy does not.
  defp applying(run) do
    case Schema.step(run.record, "mix ash.migrate", :migrate, Phases.in_slot(run)) do
      :ok ->
        :ok = Phases.store_seeded(run)
        {:ok, run}

      {:error, reason} ->
        {:error, {:migrate, Transitions.describe(reason)}, run}
    end
  end

  defp rechecked_out(%{slot: nil}), do: :ok

  defp rechecked_out(run) do
    with {:ok, head} <- Repository.head(run.world.target_workspace),
         do: Phases.checked_out(run, head)
  end

  # ⚠️ A capture that did not complete stops the publish here, before `withhold/1`
  # commits anything and before `before` is read, so the rollback unwinds nothing.
  defp snapshot(run, credential) do
    StoreSnapshots.capture(%{
      environment_ref: run.world.target.id,
      sandbox_ref: run.record.id,
      credential: credential,
      deployment_ref: run.deployment.id,
      reason: :pre_migrate
    })
  end

  # ⚠️ The redacted copy is committed into the TARGET workspace, so the applied
  # schema and the migration history agree on the next publish.
  defp withhold(run) do
    run.world.target_workspace
    |> Schema.migrations()
    |> Enum.reduce_while(:ok, fn file, :ok ->
      case withhold_one(run, file) do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp withhold_one(run, file) do
    path = Path.join(Schema.migrations_path(), file)
    absolute = Path.join(run.world.target_workspace, path)

    with {:ok, source} <- Lagrange.Storage.Backend.read(absolute),
         {:ok, version} <- MigrationClassifier.version_from_path(file) do
      redacted(run, path, source, version)
    else
      :error -> {:error, {:unreadable_migration, file}}
      {:error, reason} -> {:error, {:unreadable_migration, {file, reason}}}
    end
  end

  defp redacted(run, path, source, version) do
    case Redaction.redact(source) do
      {:ok, %{withheld: []}} ->
        :ok

      {:ok, %{source: kept, withheld: withheld}} ->
        with :ok <- record_debt(run, version, withheld),
             {:ok, _commit} <-
               Session.save(
                 run.world.target_workspace,
                 path,
                 kept,
                 Repository.platform_author(),
                 message: "Withhold #{length(withheld)} destructive operation(s) from #{path}"
               ) do
          :ok
        end

      {:error, {:unreadable, reason}} ->
        {:error, {:unreadable_migration, {path, reason}}}
    end
  end

  defp record_debt(run, version, withheld) do
    Enum.reduce_while(withheld, :ok, fn operation, :ok ->
      case Ash.create(
             PendingContraction,
             %{
               owner_ref: run.world.actor.owner_ref,
               environment_ref: run.world.target.id,
               deployment_ref: run.deployment.id,
               migration_version: version,
               operation: operation.category,
               statement: operation.statement
             },
             action: :record,
             actor: run.world.actor
           ) do
        {:ok, _row} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end
end
