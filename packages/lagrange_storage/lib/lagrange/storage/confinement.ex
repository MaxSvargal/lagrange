defmodule Lagrange.Storage.Confinement do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The one statement of *is this path inside that workspace*.

  A workspace root is `<root>/<tenant_ref>/workspaces/<environment_ref>`, so a
  path resolved one segment wrongly reads another tenant's source.

  `check_all/2` is the writer's: it refuses the whole set if any path's
  `Path.expand/2` against the expanded root is not a strict descendant.
  `check/2` is the reader's, for one path a person chose, and asks
  `Path.safe_relative/2` first, then expands.

  ⚠️ `Path.expand/2` is string arithmetic: a symlink inside the root pointing
  at `/etc/passwd` passes it.

  `Path.safe_relative/2` refuses an absolute component anywhere, so it is not
  in `check_all/2`, where an absolute path inside the workspace is accepted.
  """
  @moduledoc tier: :public

  @typedoc "The refusal both entry points share, naming every path that escaped."
  @type refusal :: {:path_escapes_workspace, [String.t()]}

  @doc """
  Refuses the whole set if any path in it escapes `root`.

  The escaping paths come back sorted, so a refusal reads the same twice.
  """
  @spec check_all(String.t(), [String.t()]) :: :ok | {:error, refusal()}
  def check_all(root, paths) when is_binary(root) and is_list(paths) do
    expanded_root = Path.expand(root)

    paths
    |> Enum.reject(&descendant?(expanded_root, Path.expand(&1, expanded_root)))
    |> case do
      [] -> :ok
      escaping -> {:error, {:path_escapes_workspace, Enum.sort(escaping)}}
    end
  end

  @doc """
  Resolves one path inside `root`, or refuses it.

  The root itself is not inside itself: `""` and `"."` name the directory, and
  every caller of this function is about to open a file.
  """
  @spec check(String.t(), String.t()) :: {:ok, String.t()} | {:error, refusal()}
  def check(root, path) when is_binary(root) and is_binary(path) do
    expanded_root = Path.expand(root)

    with {:ok, relative} when relative != "" <- Path.safe_relative(path, expanded_root),
         expanded = Path.expand(relative, expanded_root),
         true <- descendant?(expanded_root, expanded) do
      {:ok, expanded}
    else
      _ -> {:error, {:path_escapes_workspace, [path]}}
    end
  end

  defp descendant?(expanded_root, expanded_path),
    do: String.starts_with?(expanded_path, expanded_root <> "/")
end
