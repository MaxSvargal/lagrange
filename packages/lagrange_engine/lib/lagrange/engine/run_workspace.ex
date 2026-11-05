defmodule Lagrange.Engine.RunWorkspace do
  @moduledoc """
  The run's workspace as the engine sees it (`agents/FR-392`): where it is,
  and which steps work in it, by the precondition the configured pipeline
  names as `workspace_precondition`.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Workspace

  @doc "Whether `step`'s stage works in the run's workspace."
  @spec needed?(term()) :: boolean()
  def needed?(step), do: Pipelines.workspace_precondition() in Pipeline.preconditions(step)

  @doc "Whether `step`'s stage of `pipeline` works in the run's workspace."
  @spec needed?(Pipelines.pipeline() | nil, term()) :: boolean()
  def needed?(pipeline, step) do
    case Pipelines.fetch(pipeline) do
      {:ok, _module} ->
        Pipelines.workspace_precondition(pipeline) in Pipeline.preconditions(pipeline, step)

      :error ->
        false
    end
  end

  @doc "The run's workspace directory, or `nil` when it has none."
  @spec path(Run.t()) :: String.t() | nil
  def path(%Run{} = run) do
    case workspace(run) do
      {:ok, path} -> path
      {:error, _no_workspace} -> nil
    end
  end

  @doc "The run's workspace directory as `Workspace.workspace_for/2` answers it."
  @spec workspace(map()) :: {:ok, String.t()} | {:error, term()}
  def workspace(run) do
    case environment_id(run) do
      nil -> {:error, :no_environment}
      environment_id -> Workspace.workspace_for(run.tenant_id, environment_id)
    end
  end

  @doc """
  The hosting attachment the run holds or reserved (`engine/FR-435`), or
  `nil` for a run with no environment.
  """
  @spec attachment(map()) :: map() | nil
  def attachment(%{id: id, tenant_id: tenant_id}) when is_binary(id) do
    case Workspace.holder_attachment(id, authorize?: false, tenant_id: tenant_id) do
      {:ok, attachment} -> attachment
      {:error, _unreadable} -> nil
    end
  end

  def attachment(_run), do: nil

  @doc "The environment the run works in, from its attachment."
  @spec environment_id(map()) :: Ecto.UUID.t() | nil
  def environment_id(run), do: run |> attachment() |> field(:environment_id)

  @doc "The sandbox the run works in, from its attachment."
  @spec sandbox_ref(map()) :: String.t() | nil
  def sandbox_ref(run), do: run |> attachment() |> field(:sandbox_ref)

  @doc "The commit the run started from, from its attachment."
  @spec start_commit_sha(map()) :: String.t() | nil
  def start_commit_sha(run), do: run |> attachment() |> field(:start_commit_sha)

  @doc "What restoring the run's preview did, from its attachment."
  @spec restore(map()) :: map() | nil
  def restore(run), do: run |> attachment() |> field(:restore)

  defp field(nil, _key), do: nil
  defp field(attachment, key), do: Map.get(attachment, key)
end
