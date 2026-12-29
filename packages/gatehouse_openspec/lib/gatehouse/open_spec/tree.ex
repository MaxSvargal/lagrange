defmodule Gatehouse.OpenSpec.Tree do
  @moduledoc """
  The OpenSpec tree read once, for every check over it. Paths are relative
  to the project root.

  * `entries` -- every directory under `changes/` except `archive`,
    whether or not it holds a `.openspec.yaml`.
  * `changes` -- the entries that do, each with its `.openspec.yaml` body and
    its keys as `Gatehouse.OpenSpec.Metadata` parses them (`%{}` with the
    reason in `metadata_error` when it does not parse), its `tasks.md` body
    (or `nil`) and its delta specs.
  * `specs` -- `specs/*/spec.md`, as `{capability, path, body}`.
  * `archived_deltas` -- `changes/archive/*/specs/*/spec.md`, as
    `{change, path, body}`, oldest first.
  """
  @moduledoc tier: :public

  alias Gatehouse.SourceCache

  defstruct root: ".",
            dir: "openspec",
            present?: false,
            entries: [],
            changes: [],
            specs: [],
            archived_deltas: []

  @type change :: %{
          id: String.t(),
          dir: String.t(),
          yaml_path: String.t(),
          yaml: String.t(),
          metadata: Gatehouse.OpenSpec.Metadata.t(),
          metadata_error: String.t() | nil,
          tasks_path: String.t(),
          tasks: String.t() | nil,
          deltas: [{String.t(), String.t(), String.t()}]
        }

  @type t :: %__MODULE__{
          root: Path.t(),
          dir: String.t(),
          present?: boolean(),
          entries: [String.t()],
          changes: [change()],
          specs: [{String.t(), String.t(), String.t()}],
          archived_deltas: [{String.t(), String.t(), String.t()}]
        }

  @doc "Reads the tree under `root`, at the `openspec:` section's `root`."
  @spec load(Path.t(), keyword()) :: t()
  def load(root \\ Gatehouse.Config.root(), settings \\ nil) do
    settings = settings || Gatehouse.OpenSpec.settings(root)

    SourceCache.once({__MODULE__, root, settings}, fn _ -> read_tree(root, settings) end)
  end

  defp read_tree(root, settings) do
    dir = settings[:root]
    changes = changes_dir(dir)

    if File.dir?(Path.join(root, changes)) do
      %__MODULE__{
        root: root,
        dir: dir,
        present?: true,
        entries: entries(root, changes),
        changes: changes(root, settings),
        specs: read_all(root, Path.join(dir, "specs/*/spec.md"), -2),
        archived_deltas: read_all(root, Path.join(changes, "archive/*/specs/*/spec.md"), -4)
      }
    else
      %__MODULE__{root: root, dir: dir}
    end
  end

  @doc "The open changes under `root` alone, without the specs and the archive."
  @spec changes(Path.t(), keyword()) :: [change()]
  def changes(root, settings) do
    changes = changes_dir(settings[:root])

    root
    |> entries(changes)
    |> SourceCache.map(&change(root, changes, &1))
    |> Enum.reject(&is_nil/1)
  end

  defp entries(root, changes) do
    case File.ls(Path.join(root, changes)) do
      {:ok, names} ->
        names
        |> Enum.filter(&(&1 != "archive" and File.dir?(Path.join([root, changes, &1]))))
        |> Enum.sort()

      {:error, _} ->
        []
    end
  end

  @doc "The changes directory under an OpenSpec `dir`."
  def changes_dir(dir), do: Path.join(dir, "changes")

  defp change(root, changes, id) do
    dir = Path.join(changes, id)
    yaml_path = Path.join(dir, ".openspec.yaml")
    tasks_path = Path.join(dir, "tasks.md")

    if yaml = read(root, yaml_path) do
      {metadata, error} =
        case Gatehouse.OpenSpec.Metadata.parse(yaml) do
          {:ok, metadata} -> {metadata, nil}
          {:error, reason} -> {%{}, reason}
        end

      %{
        id: id,
        dir: dir,
        yaml_path: yaml_path,
        yaml: yaml,
        metadata: metadata,
        metadata_error: error,
        tasks_path: tasks_path,
        tasks: read(root, tasks_path),
        deltas: read_all(root, Path.join(dir, "specs/*/spec.md"), -2)
      }
    end
  end

  defp read(root, path) do
    case SourceCache.read(Path.join(root, path)) do
      {:ok, body} -> body
      {:error, _} -> nil
    end
  end

  defp read_all(root, pattern, index) do
    root
    |> Path.join(pattern)
    |> Path.wildcard()
    |> Enum.sort()
    |> Enum.map(fn path ->
      {:ok, body} = SourceCache.read(path)
      {path |> Path.split() |> Enum.at(index), Path.relative_to(path, root), body}
    end)
  end
end
