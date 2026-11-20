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
  this content. A file the run's git listing gives as tracked and not modified
  is looked up by its object id before it is read; any other file by the hash
  of its content (`verification/FR-1308`). With `portable: true` the result
  must be a function of the file's bytes alone: it is kept under that object
  id or content hash in a cache file whose name holds no checkout root, so a
  cloned `_build` serves it, and a save keeps only the entries this run used
  (`gates/FR-034`).
  """
  def fetch(module, name, path, fun, opts \\ []) do
    scan = {module, name, module.module_info(:md5)}
    portable = Keyword.get(opts, :portable, false)
    table = table()
    load(table, scan, portable)
    object = object_id(path)
    tag = if object, do: {:object, object}

    case tag && cached(table, scan, path, tag, portable) do
      {:ok, value} ->
        value

      _ ->
        {source, hash} =
          case once({:read, path}, &read_hashed/1) do
            {:error, reason} -> raise File.Error, reason: reason, action: "read file", path: path
            read -> read
          end

        tag = tag || {:sha256, hash}

        case cached(table, scan, path, tag, portable) do
          {:ok, value} ->
            value

          :error ->
            value = fun.(source)
            key = key(scan, path, tag, portable)
            used = if portable, do: [{{:used, key}, nil, nil}], else: []
            :ets.insert(table, [{key, tag, value}, {{:dirty, scan}, portable, nil}] ++ used)
            value
        end
    end
  end

  # A per-root scan keys a file by its path and checks the tag; a portable
  # scan keys it by the tag alone, so another checkout's entry serves it.
  defp key(scan, path, _tag, false), do: {scan, path}
  defp key(scan, _path, tag, true), do: {scan, tag}

  defp cached(table, scan, path, tag, portable) do
    key = key(scan, path, tag, portable)

    case :ets.lookup(table, key) do
      [{^key, ^tag, value}] ->
        if portable, do: :ets.insert(table, {{:used, key}, nil, nil})
        {:ok, value}

      _ ->
        :error
    end
  end

  # The object id git's index holds for `path`, when the run listed the
  # project root's files and git reports the file unmodified.
  defp object_id(path) do
    root = Gatehouse.Config.root()

    with memo when memo != nil <- Process.get(@memo),
         [{_, objects}] <- :ets.lookup(memo, {:objects, root}),
         true <- String.starts_with?(path, root <> "/") do
      Map.get(
        objects,
        binary_part(path, byte_size(root) + 1, byte_size(path) - byte_size(root) - 1)
      )
    else
      _ -> nil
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

  # Whether `once/2` keeps values: a listing shared by keys pays off only then.
  @doc false
  def memoized?, do: Process.get(@memo) != nil

  @doc """
  `fun.(key)`, once per run within `memoized/1`, else on every call. A
  process asking for a key another process of the run is computing waits
  for that value (`gates/FR-028`).
  """
  def once(key, fun) do
    case Process.get(@memo) do
      nil -> fun.(key)
      memo -> once(memo, key, fun)
    end
  end

  defp once(memo, key, fun) do
    case :ets.lookup(memo, key) do
      [{^key, value}] ->
        value

      [] ->
        if :ets.insert_new(memo, {{:computing, key}, self()}) do
          try do
            value = fun.(key)
            :ets.insert(memo, {key, value})
            value
          after
            :ets.delete(memo, {:computing, key})

            for {{:waiting, _key, ref} = row, waiter} <-
                  :ets.match_object(memo, {{:waiting, key, :_}, :_}) do
              :ets.delete(memo, row)
              send(waiter, {__MODULE__, ref})
            end
          end
        else
          await(memo, key)
          once(memo, key, fun)
        end
    end
  end

  # Sleeps until the process computing `key` stores it, gives up or dies;
  # polling would wake every waiter of a loaded machine for nothing.
  defp await(memo, key) do
    ref = make_ref()
    :ets.insert(memo, {{:waiting, key, ref}, self()})

    with [] <- :ets.lookup(memo, key),
         [{_, computer}] <- :ets.lookup(memo, {:computing, key}) do
      monitor = Process.monitor(computer)

      receive do
        {__MODULE__, ^ref} ->
          :ok

        {:DOWN, ^monitor, :process, _, _} ->
          :ets.delete_object(memo, {{:computing, key}, computer})
      end

      Process.demonitor(monitor, [:flush])
    end

    :ets.delete(memo, {:waiting, key, ref})
  end

  @doc """
  The bytes of the file at `path`, read at most once per run within
  `memoized/1` and shared with `fetch/5` (`testing/FR-1293`): `{:ok, bytes}`
  or `{:error, reason}`.
  """
  @spec read(Path.t()) :: {:ok, binary()} | {:error, File.posix()}
  def read(path) do
    case once({:read, path}, &read_hashed/1) do
      {:error, _} = error -> error
      {source, _hash} -> {:ok, source}
    end
  end

  # The `:file_reader` seam counts reads in a test (`testing/FR-1293`).
  defp read_hashed({:read, path}) do
    reader = Gatehouse.Config.override(:file_reader) || (&File.read/1)

    case reader.(path) do
      {:ok, source} -> {source, :crypto.hash(:sha256, source)}
      {:error, _} = error -> error
    end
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

  # A per-root scan keeps the rows of files that exist, tagged by object id
  # or content hash; a portable one the rows whose content a file of this run
  # held.
  defp rows(table, scan, false) do
    for {{_, file}, {_, _}, _} = row <- :ets.match_object(table, {{scan, :_}, :_, :_}),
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
          :ets.insert(table, read_rows(file(scan, portable)))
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

  defp read_rows(path) do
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
