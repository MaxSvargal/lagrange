defmodule Lagrange.Hosting.Restore do
  @moduledoc """
  Gives a holder's workspace back as it was at the start its attachment
  records, keeping the attempt (`agents/FR-335`): keeps the work under
  `refs/lagrange/attempts/<holder_ref>`, unwinds the migrations the holder
  added, reverts every non-person commit since the start in one platform
  commit, then restarts the preview so it serves the restored code.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Hosting.Attachments
  alias Lagrange.Hosting.Publish.MigrationClassifier
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Workspace.Session

  @migrations "priv/repo/migrations/"

  @doc "The ref a holder's attempt is kept under."
  @spec ref(String.t()) :: String.t()
  def ref(holder_ref), do: "refs/lagrange/attempts/" <> holder_ref

  @doc """
  Restores `holder_ref`'s workspace and answers the outcome, or `nil` when
  its attachment records no start. `unwind:` rolls back the added
  migration versions, `(versions) -> :ok | {:error, reason}`; `restart:`
  replaces the preview restart, `(environment_id) -> :ok | {:error, reason}`.
  The other options are the attachment read's.
  """
  @spec restore(String.t(), keyword()) :: map() | nil
  def restore(holder_ref, opts \\ []) do
    {unwind, opts} = Keyword.pop(opts, :unwind, fn _versions -> :ok end)
    {restart, opts} = Keyword.pop(opts, :restart, &restart/1)

    with {:ok, %{start_commit_sha: start, environment_id: environment_id} = attachment}
         when is_binary(start) and not is_nil(environment_id) <-
           Attachments.attachment(holder_ref, opts),
         {:ok, root} when is_binary(root) <-
           Filesystem.workspace_for(attachment.owner_ref, environment_id) do
      outcome = restore(attachment, root, unwind)

      if outcome["outcome"] == "restored", do: restarted(attachment, restart)

      outcome
    else
      _nothing_started -> nil
    end
  end

  defp restore(attachment, root, unwind) do
    ref = ref(attachment.holder_ref)
    author = Repository.platform_author()
    subject = "Restore the version before run " <> attachment.holder_ref

    with {:ok, versions} <- added_versions(root, attachment),
         {:ok, _kept} <- Session.keep(root, ref, attachment.start_commit_sha, subject, author),
         :ok <- unwound(versions, unwind),
         {:ok, %{commit: commit, reverted: reverted}} <-
           Session.restore(root, attachment.start_commit_sha, subject, author) do
      %{
        "outcome" => "restored",
        "ref" => ref,
        "commit" => commit,
        "reverted" => reverted,
        "unwound" => versions
      }
    else
      {:error, {:conflict, paths}} ->
        left(ref, "a later edit changes the same lines as the run", paths)

      {:error, {:unwind, reason}} ->
        left(ref, "the run's migrations could not be unwound: #{reason}", [])

      {:error, reason} ->
        left(ref, inspect(reason), [])
    end
  end

  defp left(ref, reason, paths),
    do: %{"outcome" => "left", "ref" => ref, "reason" => reason, "paths" => paths}

  defp unwound(versions, unwind) do
    case unwind.(versions) do
      :ok -> :ok
      {:error, reason} -> {:error, {:unwind, reason}}
    end
  end

  defp restarted(attachment, restart) do
    case restart.(attachment.environment_id) do
      :ok ->
        :ok

      error ->
        Logger.warning(
          "holder #{attachment.holder_ref}: preview not restarted: #{inspect(error)}"
        )
    end
  end

  defp restart(environment_id) do
    with {:ok, record} <- Lagrange.Hosting.sandbox_for_environment(environment_id),
         do: Lagrange.Hosting.MaterializedApp.restart(record)
  end

  defp added_versions(root, attachment) do
    with {:ok, entries} <- Repository.changed_since(root, attachment.start_commit_sha, "HEAD") do
      versions =
        for {:added, @migrations <> _ = path} <- entries,
            {:ok, version} <- [MigrationClassifier.version_from_path(path)],
            version not in (attachment.migrations_before || []),
            do: version

      {:ok, Enum.sort(versions)}
    end
  end
end
