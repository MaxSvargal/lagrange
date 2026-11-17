defmodule Gatehouse.SourceCache do
  @moduledoc """
  Per-file results of source scans, keyed by path and the scanning module's
  own hash and checked against the file's content hash. Each scan (module,
  name and module hash) is kept in its own file under `_build/gatehouse_cache/`,
  read the first time a run asks for it, so a run reads only the scans it
  makes and a stale scan costs nothing. Saving a scan removes the files of the
  same module and name under an older module hash or another project root,
  so a `_build` cloned from another tree is never read and its files go at the
  first save (`verification/FR-902`). A scan fetched with `portable: true`
  is the exception: its result depends on the bytes alone, so it is kept under
  the content hash in a file named without the root, a cloned `_build` serves
  it, and a save keeps only the entries a run used (`gates/FR-034`). A
  file unread for a week is removed.
  """
  @moduledoc tier: :public

  @table __MODULE__
  @unread_s 7 * 24 * 3600
  @name ~r/\A[^-]+-[0-9a-f]{32}-[0-9a-f]{32}\.etf(\.\d+)?\z/
  @memo {__MODULE__, :memo}

  @doc """
  `fun.(source)` for `path`, from the cache when `module`'s scan already read
  this content. With `portable: true` the result must be a function of the
  file's bytes alone: it is kept under the content hash in a cache file whose
  name holds no checkout root, so a cloned `_build` serves it, and a save keeps
  only the entries this run used (`gates/FR-034`).
  """
  def fetch(module, name, path, fun, opts \\ []) do
    {source, hash} = once({:read, path}, &read_hashed/1)
    scan = {module, name, module.module_info(:md5)}
    portable = Keyword.get(opts, :portable, false)
    key = if portable, do: {scan, {:content, hash}}, else: {scan, path}
    table = table()
    load(table, scan, portable)

    case :ets.lookup(table, key) do
      [{^key, ^hash, value}] ->
        if portable, do: :ets.insert(table, {{:used, key}, nil, nil})
        value

      _ ->
        value = fun.(source)
        used = if portable, do: [{{:used, key}, nil, nil}], else: []
        :ets.insert(table, [{key, hash, value}, {{:dirty, scan}, portable, nil}] ++ used)
        value
    end
  end

  @doc """
  Runs `fun.(memo)` with `once/2` computing each key at most once: files read
  and paths globbed once per run. A process `fun` starts joins with
  `memoized(memo, fun)`. Files must not change while `fun` runs.
  """
  def memoized(fun) do
    case Process.get(@memo) do
      nil ->
        memo = :ets.new(__MODULE__, [:public, :set, read_concurrency: true])

        try do
          memoized(memo, fn -> fun.(memo) end)
        after
          :ets.delete(memo)
        end

      memo ->
        fun.(memo)
    end
  end

  @doc "Runs `fun` within the run whose `memo` `memoized/1` made."
  def memoized(memo, fun) do
    previous = Process.put(@memo, memo)

    try do
      fun.()
    after
      if previous, do: Process.put(@memo, previous), else: Process.delete(@memo)
    end
  end

  @doc "`fun.(key)`, once per run within `memoized/1`, else on every call."
  def once(key, fun) do
    with memo when memo != nil <- Process.get(@memo),
         [{^key, value}] <- :ets.lookup(memo, key) do
      value
    else
      nil ->
        fun.(key)

      [] ->
        value = fun.(key)
        :ets.insert(Process.get(@memo), {key, value})
        value
    end
  end

  defp read_hashed({:read, path}) do
    source = File.read!(path)
    {source, :crypto.hash(:sha256, source)}
  end

  @doc "Writes each scan a fetch added to, and removes the files unread for a week."
  def save do
    table = table()

    for {{:dirty, scan}, portable, _} <- :ets.match_object(table, {{:dirty, :_}, :_, :_}),
        :ets.take(table, {:dirty, scan}) != [] do
      path = file(scan, portable)
      tmp = "#{path}.#{System.unique_integer([:positive])}"
      File.mkdir_p!(store())
      rows = rows(table, scan, portable)

      File.write!(tmp, :erlang.term_to_binary(rows))
      File.rename!(tmp, path)
      drop_superseded(path)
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

  @doc "The cache directory: the `:cache_dir` override, else `gatehouse_cache` beside the build's env directories."
  def store do
    Gatehouse.Config.override(:cache_dir) ||
      Path.join(Path.dirname(Mix.Project.build_path()), "gatehouse_cache")
  end

  # A per-root scan keeps the rows of files that exist; a portable one the
  # rows whose content a file of this run held.
  defp rows(table, scan, false) do
    for {{_, file}, _, _} = row <- :ets.match_object(table, {{scan, :_}, :_, :_}),
        File.exists?(file),
        do: row
  end

  defp rows(table, scan, true) do
    for {key, _, _} = row <- :ets.match_object(table, {{scan, :_}, :_, :_}),
        :ets.member(table, {:used, key}),
        do: row
  end

  defp file({module, name, _md5} = scan, portable) do
    owner = if portable, do: scan, else: {scan, Gatehouse.Config.root()}
    Path.join(store(), "#{inspect(module)}-#{hash({module, name})}-#{hash(owner)}.etf")
  end

  defp hash(term),
    do: Base.encode16(:crypto.hash(:md5, :erlang.term_to_binary(term)), case: :lower)

  defp drop_superseded(path) do
    prefix = String.replace(Path.basename(path), ~r/-[0-9a-f]{32}\.etf\z/, "")

    for {:ok, names} <- [File.ls(store())],
        name <- names,
        name != Path.basename(path),
        (String.starts_with?(name, prefix <> "-") and String.ends_with?(name, ".etf")) or
          not Regex.match?(@name, name),
        do: File.rm(Path.join(store(), name))
  end

  defp load(table, scan, portable) do
    cond do
      :ets.member(table, {:loaded, scan}) ->
        :ok

      :ets.insert_new(table, {{:loading, scan}, self(), nil}) ->
        try do
          :ets.insert(table, read(file(scan, portable)))
        after
          :ets.insert(table, {{:loaded, scan}, nil, nil})
        end

      true ->
        release_dead_loader(table, scan)
        Process.sleep(5)
        load(table, scan, portable)
    end
  end

  defp release_dead_loader(table, scan) do
    with [{_, loader, _} = row] when is_pid(loader) <- :ets.lookup(table, {:loading, scan}),
         false <- Process.alive?(loader) do
      :ets.delete_object(table, row)
    end
  end

  defp read(path) do
    with {:ok, binary} <- File.read(path),
         {:ok, rows} when is_list(rows) <- safe_decode(binary) do
      File.touch(path)
      rows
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
