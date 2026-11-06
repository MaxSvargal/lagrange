defmodule Lagrange.Storage.Confinement do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The one statement of *is this path inside that workspace*.

  The materializer (writing) and the code view (reading) both compose a
  caller's path with a workspace root, so the rule lives here once: two copies
  could disagree, and disagreement is disclosure. A workspace root is
  `<root>/<tenant_ref>/workspaces/<environment_ref>`, so a path resolved one
  segment wrongly reads another tenant's application source.

  ## Two entry points

  `check_all/2` is the writer's. It is handed paths it composed itself and
  refuses the **whole set** if any one escapes: writing the safe half first
  would already do the damage. A path is inside when its `Path.expand/2`
  against the expanded root is a strict descendant of that root.

  `check/2` is the reader's. It is handed one path a person chose, a different
  threat, so it is the stricter of the two.

  ## Expansion is lexical; `Path.safe_relative/2` is not

  ⚠️ `Path.expand/2` is string arithmetic: a symlink inside the root pointing
  at `/etc/passwd` passes it, and a reader then follows the link out.

  `Path.safe_relative/2` also refuses an absolute path, a `..` above the root,
  and a symbolic link pointing above the root, so `check/2` asks it first and
  expands afterwards. It is a first gate, not the boundary: expansion still
  refuses every `../` on its own.

  It errs inward: it refuses an absolute component anywhere, so a symlink whose
  target is an absolute path back inside the workspace is refused too.
  Materialization writes no symlinks, so the cost is a file the code view
  declines to open, never a file outside the workspace that it opens.

  It is deliberately **not** in `check_all/2`: there it would refuse an absolute
  path naming a file genuinely inside the workspace, which the materializer
  accepts.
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
