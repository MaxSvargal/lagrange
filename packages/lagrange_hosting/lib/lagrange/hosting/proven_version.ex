defmodule Lagrange.Hosting.ProvenVersion do
  @moduledoc "The last version a proof passed on, per environment (`sandbox/FR-248`)."
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Hosting.Environment
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Workspace.Session

  @doc """
  Returns `outcome` unchanged; on `{:passed, _}` first commits the workspace
  and records its head and tree on the environment. A merge in progress whose
  conflicted files hold no marker is concluded first.
  """
  @spec recorded(outcome, String.t() | nil, String.t()) :: outcome when outcome: tuple()
  def recorded({:passed, _report} = outcome, environment_id, workspace)
      when is_binary(environment_id) do
    with {:ok, _} <- checkpoint(workspace),
         {:ok, commit} <- Repository.head(workspace),
         {:ok, tree} <- Repository.tree(workspace),
         {:ok, environment} <- Ash.get(Environment, environment_id, authorize?: false),
         {:ok, _} <-
           Ash.update(environment, %{commit_sha: commit, tree_sha: tree},
             action: :record_proof,
             authorize?: false
           ) do
      outcome
    else
      error ->
        Logger.warning("proven version not recorded for #{environment_id}: #{inspect(error)}")
        outcome
    end
  end

  def recorded(outcome, _environment_id, _workspace), do: outcome

  @doc "Whether `tree` is the environment's proven tree."
  @spec proven?(Environment.t(), String.t()) :: boolean()
  def proven?(%Environment{proven_tree_sha: proven}, tree),
    do: is_binary(proven) and proven == tree

  defp checkpoint(workspace) do
    case Session.checkpoint(workspace, Repository.platform_author()) do
      {:ok, sha} -> {:ok, sha}
      :unchanged -> {:ok, :unchanged}
      {:merge_in_progress, paths} -> conclude(workspace, paths)
      other -> other
    end
  end

  # A passed proof over a merge whose conflicted files hold no marker is the
  # resolution, so it concludes the merge (`sandbox/FR-346`).
  defp conclude(workspace, paths) do
    if Enum.any?(paths, &marked?(Path.join(workspace, &1))) do
      {:merge_in_progress, paths}
    else
      Session.commit(workspace, "Conclude the merge", Repository.platform_author())
    end
  end

  defp marked?(path) do
    case Lagrange.Storage.Backend.read(path) do
      {:ok, source} -> Regex.match?(~r/^(<{7}|>{7})( |$)|^={7}$/m, source)
      {:error, _} -> false
    end
  end
end
