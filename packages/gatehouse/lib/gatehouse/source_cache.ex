defmodule Gatehouse.SourceCache do
  @moduledoc """
  Per-file results of source scans, keyed by path and the scanning module's
  own hash and checked against the file's content hash. Each scan (module,
  name and module hash) is kept in its own file under `_build/gatehouse_cache/`,
  read the first time a run asks for it, so a run reads only the scans it
  makes and a stale scan costs nothing; a file unread for a week is removed.
  """

  @table __MODULE__
  @unread_s 7 * 24 * 3600

  @doc "`fun.(source)` for `path`, from the cache when `module`'s scan already read this content."
  def fetch(module, name, path, fun) do
    source = File.read!(path)
    scan = {module, name, module.module_info(:md5)}
    key = {scan, path}
    hash = :crypto.hash(:sha256, source)
    table = table()
    load(table, scan)

    case :ets.lookup(table, key) do
      [{^key, ^hash, value}] ->
        value

      _ ->
        value = fun.(source)
        :ets.insert(table, [{key, hash, value}, {{:dirty, scan}, nil, nil}])
        value
    end
  end

  @doc "Writes each scan a fetch added to, and removes the files unread for a week."
  def save do
    table = table()

    for {{:dirty, scan}, _, _} <- :ets.match_object(table, {{:dirty, :_}, :_, :_}),
        :ets.take(table, {:dirty, scan}) != [] do
      path = file(scan)
      tmp = "#{path}.#{System.unique_integer([:positive])}"
      File.mkdir_p!(store())
      File.write!(tmp, :erlang.term_to_binary(:ets.match_object(table, {{scan, :_}, :_, :_})))
      File.rename!(tmp, path)
    end

    cutoff = System.os_time(:second) - @unread_s

    for {:ok, names} <- [File.ls(store())],
        name <- names,
        path = Path.join(store(), name),
        {:ok, %{mtime: mtime}} <- [File.stat(path, time: :posix)],
        mtime < cutoff,
        do: File.rm(path)

    :ok
  end

  @doc "The cache directory: `:gatehouse, :cache_dir`, else `gatehouse_cache` beside the build's env directories."
  def store do
    Application.get_env(:gatehouse, :cache_dir) ||
      Path.join(Path.dirname(Mix.Project.build_path()), "gatehouse_cache")
  end

  defp file(scan) do
    {module, _name, _md5} = scan
    hash = Base.url_encode64(:crypto.hash(:md5, :erlang.term_to_binary(scan)), padding: false)
    Path.join(store(), "#{inspect(module)}-#{hash}.etf")
  end

  defp load(table, scan) do
    cond do
      :ets.member(table, {:loaded, scan}) ->
        :ok

      :ets.insert_new(table, {{:loading, scan}, nil, nil}) ->
        try do
          :ets.insert(table, read(file(scan)))
        after
          :ets.insert(table, {{:loaded, scan}, nil, nil})
        end

      true ->
        Process.sleep(5)
        load(table, scan)
    end
  end

  defp read(path) do
    with {:ok, binary} <- File.read(path),
         {:ok, rows} when is_list(rows) <- safe_decode(binary) do
      File.touch(path)
      Enum.filter(rows, fn {{_, file}, _, _} -> File.exists?(file) end)
    else
      _ -> []
    end
  end

  defp safe_decode(binary) do
    {:ok, :erlang.binary_to_term(binary)}
  rescue
    ArgumentError -> :error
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
          :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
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
end
