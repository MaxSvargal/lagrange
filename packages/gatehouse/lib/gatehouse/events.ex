defmodule Gatehouse.Events do
  @moduledoc """
  The event file: one JSON line per recorded outcome, wait or cost, in
  `gatehouse/events.jsonl` under the checkout's common git directory beside
  the catch ledger (`verification/FR-1127`). Each event carries the lane's
  context from `GATEHOUSE_*`, then the lane context file in the worktree's
  private git directory, then git; `ctx` names the source. Its `data` holds
  numbers, booleans and keys, never text (`verification/FR-1128`).
  """
  @moduledoc tier: :public

  @file_name "events.jsonl"
  @lane_file "gatehouse-lane.json"
  @keys ~w(lane change task actor model effort)
  @actors ~w(person orchestrator subagent loop unknown)
  @max_line 4096
  @max_key 80

  @type event :: %{String.t() => term()}

  @doc "The events file's absolute path for the checkout at `root`, or nil outside git."
  @spec path(Path.t()) :: Path.t() | nil
  def path(root) do
    case git(root, ~w(rev-parse --git-common-dir)) do
      {:ok, dir} -> Path.join([Path.expand(dir, root), "gatehouse", @file_name])
      :error -> nil
    end
  end

  @doc "The lane context file's path for the worktree at `root`, or nil outside git."
  @spec lane_file(Path.t()) :: Path.t() | nil
  def lane_file(root) do
    case git(root, ~w(rev-parse --absolute-git-dir)) do
      {:ok, dir} -> Path.join(dir, @lane_file)
      :error -> nil
    end
  end

  @doc """
  Writes the lane context file of the worktree at `root` from `args`
  (`--change`, `--task`, `--actor`, `--model`, `--effort`) and returns its
  path.
  """
  @spec write_context(Path.t(), [String.t()]) :: Path.t()
  def write_context(root, args) do
    strict = [change: :string, task: :string, actor: :string, model: :string, effort: :string]

    opts =
      case OptionParser.parse(args, strict: strict) do
        {opts, [], []} ->
          opts

        _ ->
          raise ArgumentError,
                "lane context: expected --change, --task, --actor, --model, --effort"
      end

    path = lane_file(root) || raise ArgumentError, "lane context: #{root} is not in git"
    File.write!(path, JSON.encode!(Map.new(opts, fn {k, v} -> {Atom.to_string(k), v} end)))
    path
  end

  @doc """
  The context of an event recorded at `root`: `repo`, `sha`, `ctx` and the
  keys lane, change, task, actor, model and effort, each from `env`
  (`GATEHOUSE_<KEY>`), then the lane context file, then git (lane is the
  branch); actor last from `CLAUDECODE`. The diff checks' actors
  (`Gatehouse.Actor`) map: `agent` is `loop` under `GATEHOUSE_LOOP=1`, else
  `subagent`, and `runner` is `loop`. `ctx` is `env` when a variable set a
  value, else `lane` when the lane file did, else `inferred`.
  """
  @spec context(Path.t(), %{String.t() => String.t()}) :: %{String.t() => term()}
  def context(root, env \\ System.get_env()) do
    from_env =
      for key <- @keys,
          value = present(env["GATEHOUSE_" <> String.upcase(key)]),
          into: %{},
          do: {key, value}

    from_file = Map.take(read_lane_file(root), @keys)
    from_git = %{"lane" => branch(root)}
    merged = from_git |> Map.merge(from_file) |> Map.merge(from_env)

    {actor, inferred?} =
      case merged["actor"] do
        nil -> {if(env["CLAUDECODE"] == "1", do: "orchestrator", else: "person"), true}
        actor when actor in @actors -> {actor, false}
        "agent" -> {if(env["GATEHOUSE_LOOP"] == "1", do: "loop", else: "subagent"), false}
        "runner" -> {"loop", false}
        _other -> {"unknown", false}
      end

    ctx =
      cond do
        from_env != %{} -> "env"
        from_file != %{} -> "lane"
        inferred? -> "inferred"
        true -> "git"
      end

    @keys
    |> Map.new(&{&1, merged[&1]})
    |> Map.merge(%{"actor" => actor, "ctx" => ctx, "repo" => repo(root), "sha" => head(root)})
  end

  @doc """
  Appends one event of `kind` with `data` for the checkout at `root`.
  `source:` the writer's name; `env:` the environment the context is read
  from; `at:` the time, now by default; `test:` overrides the test mark,
  which is set while ExUnit runs or for a root below the system
  temporary directory; `context:` values over the resolved context;
  `extra:` top-level keys such as `imported`. A string in `data` that is
  longer than 80 bytes or holds whitespace refuses the event. Returns
  `{:error, line}` naming the unwritten file, for the writer to print.
  """
  @spec append(Path.t(), String.t(), map(), keyword()) :: :ok | {:error, String.t()}
  def append(root, kind, data, opts \\ []) do
    with path when is_binary(path) <-
           path(root) || {:error, "events not written: #{root} is not in git"},
         :ok <- text_free(data),
         line = line(build(root, kind, data, opts)),
         :ok <- fit(line),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, line, [:append]) do
      :ok
    else
      {:error, reason} when is_atom(reason) ->
        {:error, "events not written: #{path(root)}: #{:file.format_error(reason)}"}

      {:error, message} ->
        {:error, message}
    end
  end

  @doc """
  The events of the file at `root`, in order, less exclusion rows, test
  events and excluded events. `with_test:` keeps test events,
  `with_excluded:` excluded ones; `kind:` keeps one kind.
  """
  @spec read(Path.t(), keyword()) :: [event()]
  def read(root, opts \\ []) do
    events = decode(root)
    excluded = if opts[:with_excluded], do: MapSet.new(), else: excluded(events)

    for %{"kind" => kind} = event <- events,
        kind != "exclude",
        opts[:with_test] || event["test"] != true,
        not MapSet.member?(excluded, event["id"]),
        opts[:kind] in [nil, kind],
        do: event
  end

  @doc "The number of events `read/2` returns with `opts`."
  @spec count(Path.t(), keyword()) :: non_neg_integer()
  def count(root, opts \\ []), do: length(read(root, opts))

  @doc """
  Appends an `exclude` event naming event `ids` and a `reason` key; readers
  skip those events from then on, and no row is edited (`verification/FR-1128`).
  `opts` as for `append/4`.
  """
  @spec exclude(Path.t(), [String.t()], String.t(), keyword()) :: :ok | {:error, String.t()}
  def exclude(root, ids, reason, opts \\ []),
    do:
      append(
        root,
        "exclude",
        %{"ids" => ids, "reason" => key(reason)},
        [source: "exclude"] ++ opts
      )

  @doc false
  @spec decode(Path.t()) :: [event()]
  def decode(root) do
    with path when is_binary(path) <- path(root),
         {:ok, text} <- File.read(path) do
      for line <- String.split(text, "\n", trim: true),
          {:ok, %{} = event} <- [JSON.decode(line)],
          do: event
    else
      _ -> []
    end
  end

  @doc false
  @spec excluded([event()]) :: MapSet.t(String.t())
  def excluded(events) do
    for %{"kind" => "exclude", "data" => %{"ids" => ids}} <- events,
        id <- ids,
        into: MapSet.new(),
        do: id
  end

  @doc """
  Folds the events older than the retention into weekly `aggregate` rows,
  by `Gatehouse.Events.Compact`; `now:` and `retain_days:` override the
  clock and `.gatehouse.exs`'s `events: [retain_days:]` (180).
  """
  @spec compact(Path.t(), keyword()) :: :ok | {:error, String.t()}
  def compact(root, opts \\ []), do: Gatehouse.Events.Compact.run(root, opts)

  @doc false
  @spec line(event()) :: String.t()
  def line(event) do
    order = ~w(v id at repo lane change task actor model effort sha kind source ctx)
    rest = event |> Map.drop(order ++ ["data"]) |> Enum.sort()
    pairs = Enum.map(order, &{&1, event[&1]}) ++ rest ++ [{"data", event["data"]}]

    "{" <>
      Enum.map_join(pairs, ",", fn {k, v} -> JSON.encode!(k) <> ":" <> JSON.encode!(v) end) <>
      "}\n"
  end

  @doc false
  @spec id(term()) :: String.t()
  def id(term),
    do:
      :crypto.hash(:sha256, :erlang.term_to_binary(term))
      |> Base.encode16(case: :lower)
      |> binary_part(0, 16)

  @doc false
  # Runs `fun` holding the events file's lock, a sibling file created
  # exclusively; a lock older than ten minutes is a dead holder's.
  @spec locked(Path.t(), (-> result)) :: result when result: term()
  def locked(path, fun) do
    lock = path <> ".lock"
    File.mkdir_p!(Path.dirname(path))
    take_lock(lock, 300)

    try do
      fun.()
    after
      File.rm(lock)
    end
  end

  defp take_lock(lock, tries) do
    case File.open(lock, [:write, :exclusive]) do
      {:ok, io} ->
        File.close(io)

      {:error, :eexist} when tries > 0 ->
        if stale?(lock), do: File.rm(lock), else: Process.sleep(100)
        take_lock(lock, tries - 1)

      {:error, reason} ->
        raise "events lock #{lock}: #{:file.format_error(reason)}"
    end
  end

  defp stale?(lock) do
    case File.stat(lock, time: :posix) do
      {:ok, %{mtime: mtime}} -> System.os_time(:second) - mtime > 600
      _ -> false
    end
  end

  defp build(root, kind, data, opts) do
    context =
      root
      |> context(Keyword.get_lazy(opts, :env, &System.get_env/0))
      |> Map.merge(Keyword.get(opts, :context, %{}))

    at = Keyword.get_lazy(opts, :at, fn -> DateTime.utc_now() end)

    event =
      context
      |> Map.merge(%{
        "v" => 1,
        "at" => at |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
        "kind" => kind,
        "source" => opts[:source],
        "data" => data
      })
      |> Map.merge(Keyword.get(opts, :extra, %{}))
      |> then(&if test?(root, opts), do: Map.put(&1, "test", true), else: &1)

    Map.put(event, "id", Keyword.get_lazy(opts, :id, fn -> id(event) end))
  end

  @doc "`name` as a key an event may hold: whitespace runs become `_`, cut to 80 bytes."
  @spec key(String.t()) :: String.t()
  def key(name), do: name |> String.replace(~r/\s+/u, "_") |> String.slice(0, @max_key)

  @doc """
  A finding's signature: the first 12 hex of SHA-256 over its first line
  with absolute paths, hex runs and digits replaced by placeholders.
  """
  @spec signature(String.t()) :: String.t()
  def signature(text) do
    text
    |> String.split("\n", parts: 2)
    |> hd()
    |> String.replace(~r<(?:/[^\s/:"'(),]+){2,}>, "<path>")
    |> String.replace(~r/\b[0-9a-f]{7,}\b/i, "<hex>")
    |> String.replace(~r/\d+/, "<n>")
    |> String.trim()
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 12)
  end

  defp text_free(value, at \\ "data")

  defp text_free(value, at) when is_map(value) do
    Enum.reduce_while(value, :ok, fn {k, v}, :ok ->
      case text_free(v, "#{at}.#{k}") do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp text_free(value, at) when is_list(value) do
    Enum.reduce_while(value, :ok, fn v, :ok ->
      case text_free(v, at) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp text_free(value, at) when is_binary(value) do
    if byte_size(value) > @max_key or String.match?(value, ~r/\s/u),
      do: {:error, "events not written: #{at} holds text, not a key"},
      else: :ok
  end

  defp text_free(_value, _at), do: :ok

  defp fit(line) when byte_size(line) > @max_line,
    do: {:error, "events not written: the event is #{byte_size(line)} bytes, over #{@max_line}"}

  defp fit(_line), do: :ok

  defp test?(root, opts) do
    case Keyword.fetch(opts, :test) do
      {:ok, test?} -> test?
      :error -> test_run?() or below_tmp?(root)
    end
  end

  # A test run is ExUnit running in this VM, not `Mix.env() == :test`: a
  # gate's preferred environment is `:test`, and its events are live.
  @doc false
  @spec test_run?() :: boolean()
  def test_run?, do: List.keymember?(Application.started_applications(), :ex_unit, 0)

  # A root below the system temporary directory is a scratch checkout.
  @doc false
  @spec below_tmp?(Path.t()) :: boolean()
  def below_tmp?(root) do
    tmp = System.tmp_dir!() |> Path.expand() |> real()
    String.starts_with?(real(Path.expand(root)) <> "/", tmp <> "/")
  end

  defp real(path) do
    case :file.read_link_all(path) do
      {:ok, target} -> Path.expand(to_string(target), Path.dirname(path))
      _ -> path
    end
  end

  defp read_lane_file(root) do
    with path when is_binary(path) <- lane_file(root),
         {:ok, text} <- File.read(path),
         {:ok, %{} = map} <- JSON.decode(text) do
      for {k, v} <- map, is_binary(v) and v != "", into: %{}, do: {k, v}
    else
      _ -> %{}
    end
  end

  defp branch(root) do
    case git(root, ~w(symbolic-ref --short -q HEAD)) do
      {:ok, branch} -> branch
      :error -> nil
    end
  end

  defp head(root) do
    case git(root, ~w(rev-parse HEAD)) do
      {:ok, sha} -> sha
      :error -> nil
    end
  end

  defp repo(root) do
    configured =
      try do
        Gatehouse.Config.get(:repo, nil, root)
      rescue
        _ -> nil
      end

    configured || main_checkout(root)
  end

  defp main_checkout(root) do
    case git(root, ~w(rev-parse --git-common-dir)) do
      {:ok, dir} ->
        common = Path.expand(dir, root)

        if Path.basename(common) == ".git",
          do: common |> Path.dirname() |> Path.basename(),
          else: Path.basename(common, ".git")

      :error ->
        nil
    end
  end

  defp present(value) when value in [nil, ""], do: nil
  defp present(value), do: value

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  rescue
    _ -> :error
  end
end
