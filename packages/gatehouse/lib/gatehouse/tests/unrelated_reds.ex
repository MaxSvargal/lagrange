defmodule Gatehouse.Tests.UnrelatedReds do
  @moduledoc """
  Red test files judged against the diff (`testing/FR-2080`). Each red is
  recorded beside the pass store (`unrelated-reds`) with its tree and whether
  the diff from the base reached the file's closure. A file red on two trees
  whose diffs both miss it is quarantined (`quarantined`, one record per
  file with the two trees, their messages and the tracked item
  `unrelated-red/<file>`) and no longer counts red while unreached; removing
  the record closes the item. A reached red always counts, and an empty diff
  reaches every file.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @fields ~w(file tree reached message item reds)

  @type red :: %{file: Path.t(), tree: String.t(), reached: boolean(), message: String.t()}

  @doc """
  Judges `reds` (`%{file => message}`, repository-relative files) on `tree`,
  `reached` the files whose closure the tree's diff reaches. Returns the
  files still counted red and those quarantined.
  """
  @spec judge(Path.t(), String.t(), %{Path.t() => String.t()}, MapSet.t()) ::
          %{red: [Path.t()], quarantined: [Path.t()]}
  def judge(store, tree, reds, reached) do
    judged =
      for {file, message} <- Enum.sort(reds) do
        red = %{file: file, tree: tree, reached: MapSet.member?(reached, file), message: message}
        earlier = for row <- rows(store, file), not row.reached, row.tree != tree, do: row
        write(Store.beside(store, "unrelated-reds"), name(file) <> "." <> tree, red)
        {file, verdict(store, red, earlier)}
      end

    %{
      red: for({file, :red} <- judged, do: file),
      quarantined: for({file, :quarantined} <- judged, do: file)
    }
  end

  defp verdict(_store, %{reached: true}, _earlier), do: :red

  defp verdict(store, red, earlier) do
    cond do
      quarantine(store, red.file) != nil ->
        :quarantined

      earlier != [] ->
        first = Enum.min_by(earlier, & &1.tree)

        write(Store.beside(store, "quarantined"), name(red.file), %{
          file: red.file,
          item: item(red.file),
          reds: [first, red]
        })

        :quarantined

      true ->
        :red
    end
  end

  @doc """
  The files of `files` whose closure the diff of `root` from `base` reaches;
  every file when the diff is empty, as on the base's own tree, or cannot be
  read.
  """
  @spec reached(Path.t(), [Path.t()], String.t()) :: MapSet.t()
  def reached(root, files, base) do
    case Gatehouse.Base.changes(root, base) do
      {:ok, [_ | _] = changes} ->
        changed = MapSet.new(changes, &elem(&1, 1))
        graph = Closure.build(root)

        for file <- files,
            not MapSet.disjoint?(Closure.closure_in(graph, file), changed),
            into: MapSet.new(),
            do: file

      _empty_or_unread ->
        MapSet.new(files)
    end
  end

  @doc "The tracked item of a quarantined `file`."
  @spec item(Path.t()) :: String.t()
  def item(file), do: "unrelated-red/" <> file

  @doc "The quarantine record of `file`, or nil."
  @spec quarantine(Path.t(), Path.t()) :: map() | nil
  def quarantine(store, file), do: read(Path.join(Store.beside(store, "quarantined"), name(file)))

  @doc "Every quarantine record beside `store`, by file."
  @spec quarantined(Path.t()) :: [map()]
  def quarantined(store) do
    dir = Store.beside(store, "quarantined")

    case File.ls(dir) do
      {:ok, names} ->
        names
        |> Enum.reject(&String.starts_with?(&1, "."))
        |> Enum.map(&read(Path.join(dir, &1)))
        |> Enum.reject(&is_nil/1)
        |> Enum.sort_by(& &1.file)

      {:error, _} ->
        []
    end
  end

  @doc "One line per quarantine record: the file, its item and the two trees."
  @spec lines(Path.t()) :: [String.t()]
  def lines(store) do
    for %{file: file, item: item, reds: reds} <- quarantined(store) do
      trees = Enum.map_join(reds, ", ", &String.slice(&1.tree, 0, 12))
      "#{file}: quarantined as #{item}, red on unrelated trees #{trees}"
    end
  end

  defp rows(store, file) do
    dir = Store.beside(store, "unrelated-reds")

    case File.ls(dir) do
      {:ok, names} ->
        prefix = name(file) <> "."

        for name <- names,
            String.starts_with?(name, prefix),
            row = read(Path.join(dir, name)),
            row != nil,
            do: row

      {:error, _} ->
        []
    end
  end

  defp name(file), do: Base.encode16(:crypto.hash(:sha256, file), case: :lower)

  defp write(dir, name, term) do
    File.mkdir_p!(dir)
    Gatehouse.AtomicFile.write!(Path.join(dir, name), JSON.encode!(term))
  end

  defp read(path) do
    case File.read(path) do
      {:ok, text} -> text |> JSON.decode() |> record()
      {:error, _} -> nil
    end
  end

  defp record({:ok, map}) when is_map(map),
    do:
      for(
        {k, v} <- map,
        k in @fields,
        into: %{},
        do: {String.to_existing_atom(k), record({:ok, v})}
      )

  defp record({:ok, list}) when is_list(list), do: Enum.map(list, &record({:ok, &1}))
  defp record({:ok, value}), do: value
  defp record({:error, _}), do: nil
end
