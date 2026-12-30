defmodule Gatehouse.Tests.Lookup do
  @moduledoc """
  The listed files that a path or a glob in a project's text names
  (`testing/FR-001`). One lookup asks the file system about each path once, for
  the same few stand in most files.
  """
  @moduledoc tier: :internal

  alias Gatehouse.RawFile

  @enforce_keys [:root, :listed, :asked]
  defstruct [:root, :listed, :asked]

  @type t :: %__MODULE__{root: Path.t(), listed: MapSet.t(Path.t()), asked: :ets.table()}

  @doc "A lookup over the `files` listed under `root`, for the life of the caller or until `delete/1`."
  @spec new(Path.t(), Enumerable.t()) :: t()
  def new(root, files) do
    asked = :ets.new(__MODULE__, [:public, read_concurrency: true, write_concurrency: true])
    %__MODULE__{root: Path.expand(root), listed: MapSet.new(files), asked: asked}
  end

  @spec delete(t()) :: true
  def delete(%__MODULE__{asked: asked}), do: :ets.delete(asked)

  @spec listed?(t(), Path.t()) :: boolean()
  def listed?(%__MODULE__{listed: listed}, path), do: MapSet.member?(listed, path)

  @doc "The listed files the full `pattern` matches, or nil where it matches no file at all."
  @spec glob(t(), Path.t()) :: [Path.t()] | nil
  def glob(%__MODULE__{root: root} = lookup, pattern) do
    once(lookup, {:glob, pattern}, fn ->
      paths = wildcard(pattern)

      case for(
             path <- paths,
             file = Path.relative_to(path, root),
             listed?(lookup, file),
             do: file
           ) do
        [] -> if Enum.any?(paths, &RawFile.regular?/1), do: []
        files -> files
      end
    end)
  end

  @doc "The listed files under the first of `guard`'s places, from `dir` up to the root."
  @spec guarded(t(), Path.t(), Path.t()) :: [Path.t()]
  def guarded(%__MODULE__{root: root} = lookup, guard, dir) do
    dir
    |> Stream.iterate(&Path.dirname/1)
    |> Enum.take_while(&(&1 == root or String.starts_with?(&1, root <> "/")))
    |> Enum.map(&Path.expand(guard, &1))
    |> Enum.find_value([], fn full ->
      cond do
        regular?(lookup, full) ->
          Enum.filter([Path.relative_to(full, root)], &listed?(lookup, &1))

        dir?(lookup, full) ->
          glob(lookup, Path.join(full, "**")) || []

        true ->
          nil
      end
    end)
  end

  @doc "Whether the full `path` is a regular file."
  @spec regular?(t(), Path.t()) :: boolean()
  def regular?(lookup, path),
    do: dir?(lookup, Path.dirname(path)) and once(lookup, path, fn -> RawFile.regular?(path) end)

  @doc "Whether the full `path` is a directory: nothing under a missing one is asked for."
  @spec dir?(t(), Path.t()) :: boolean()
  def dir?(lookup, path) do
    once(lookup, {:dir, path}, fn ->
      (path == "/" or dir?(lookup, Path.dirname(path))) and RawFile.dir?(path)
    end)
  end

  defp once(%__MODULE__{asked: asked}, key, fun) do
    case :ets.lookup(asked, key) do
      [{_key, found}] ->
        found

      [] ->
        found = fun.()
        :ets.insert(asked, {key, found})
        found
    end
  end

  defp wildcard(pattern) do
    RawFile.wildcard(pattern)
  rescue
    ErlangError -> []
  end
end
