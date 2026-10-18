defmodule Ops.SourceCache do
  @moduledoc """
  Per-file results of the source scans (`Ops.DomainGraph`, `Ops.ContextExports`,
  `Ops.Layers`), keyed by path and the scanning module's own hash and checked
  against the file's content hash, and kept in `_build/ops_cache.etf` between runs. A whole-tree verdict
  then re-parses only the files that changed.
  """

  @store Path.expand("../../_build/ops_cache.etf", __DIR__)
  @table __MODULE__

  @doc "`fun.(source)` for `path`, from the cache when `module`'s scan already read this content."
  def fetch(module, name, path, fun) do
    source = File.read!(path)
    key = {module, name, module.module_info(:md5), path}
    hash = :crypto.hash(:sha256, source)
    table = table()

    case :ets.lookup(table, key) do
      [{^key, ^hash, value}] ->
        value

      _ ->
        value = fun.(source)
        :ets.insert(table, {key, hash, value})
        :ets.insert(table, {:dirty, nil, nil})
        value
    end
  end

  @doc "Writes the cache when a fetch added to it."
  def save do
    table = table()

    if :ets.take(table, :dirty) != [] do
      kept = for {{_, _, _, _}, _, _} = row <- :ets.tab2list(table), do: row

      tmp = "#{@store}.#{System.unique_integer([:positive])}"
      File.mkdir_p!(Path.dirname(@store))
      File.write!(tmp, :erlang.term_to_binary(kept))
      File.rename!(tmp, @store)
    end

    :ok
  end

  defp table do
    if :ets.whereis(@table) == :undefined, do: create()
    @table
  end

  defp create do
    parent = self()

    spawn(fn ->
      try do
        Process.register(self(), @table)
      rescue
        ArgumentError -> send(parent, :busy)
      else
        true ->
          staging =
            :ets.new(:"#{@table}.loading", [:named_table, :public, :set, read_concurrency: true])

          :ets.insert(staging, load())
          :ets.rename(staging, @table)
          send(parent, :ready)
          Process.sleep(:infinity)
      end
    end)

    receive do
      :ready -> :ok
      :busy -> await()
    end
  end

  defp await do
    cond do
      :ets.whereis(@table) != :undefined -> :ok
      Process.whereis(@table) == nil -> create()
      true -> Process.sleep(5) && await()
    end
  end

  defp load do
    with {:ok, binary} <- File.read(@store),
         {:ok, rows} when is_list(rows) <- safe_decode(binary) do
      present =
        rows
        |> Enum.map(fn {{_, _, _, path}, _, _} -> path end)
        |> Enum.uniq()
        |> Enum.filter(&File.exists?/1)
        |> MapSet.new()

      Enum.filter(rows, fn {{_, _, _, path}, _, _} -> MapSet.member?(present, path) end)
    else
      _ -> []
    end
  end

  defp safe_decode(binary) do
    {:ok, :erlang.binary_to_term(binary)}
  rescue
    ArgumentError -> :error
  end
end
