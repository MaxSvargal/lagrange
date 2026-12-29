defmodule Lagrange.Hosting.StandIn do
  @moduledoc """
  Whether a workspace's open merge keeps its application from starting there,
  and the commit that runs instead (`sandbox/FR-1593`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Slots
  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Repository

  @doc "The conflicted paths of `root`'s open merge while one of them holds a marker, else `[]`."
  @spec held(String.t()) :: [String.t()]
  def held(root) do
    paths = if Repository.merging?(root), do: Repository.conflicts(root), else: []
    if Enum.any?(paths, &marked?(Path.join(root, &1))), do: paths, else: []
  end

  @doc "The proven commit of `record`'s environment, or `HEAD` when `root` holds none."
  @spec commit(map(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def commit(%{environment_ref: environment_id}, root) do
    with {:ok, %{proven_commit_sha: sha}} when is_binary(sha) <-
           Ash.get(Environment, environment_id, authorize?: false),
         {:ok, _tree} <- Repository.tree(root, sha) do
      {:ok, sha}
    else
      _none -> Repository.head(root)
    end
  end

  @doc "The commit that stands in for `record`'s workspace now, or `nil`."
  @spec standing(struct()) :: String.t() | nil
  def standing(%{workspace_path: root}) when is_binary(root),
    do: if(Slots.serving(root) == :root, do: Slots.standing(root))

  def standing(_record), do: nil

  @doc "The slot whose process serves `record`'s site: the stand-in's while one runs."
  @spec running(struct()) :: Slots.serving()
  def running(%{workspace_path: root} = record) when is_binary(root),
    do: if(standing(record), do: "a", else: Slots.serving(root))

  def running(_record), do: :root

  @doc "Whether a stand-in runs for a merge that no longer needs one."
  @spec over?(struct()) :: boolean()
  def over?(record), do: standing(record) != nil and held(record.workspace_path) == []

  defp marked?(path) do
    case Backend.read(path) do
      {:ok, source} -> Regex.match?(~r/^(<{7}|>{7})( |$)|^={7}$/m, source)
      {:error, _} -> false
    end
  end
end
