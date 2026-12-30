defmodule Gatehouse.Tests.Store do
  @moduledoc """
  Recorded passes: one empty file per passing key, under the git common
  directory so every worktree shares it. The directory is `tests: [store:]`
  in `.gatehouse.exs`, used as given when it starts with `/` or `~` so
  clones of one user share it (`testing/FR-1533`); a relative name lives
  under `GATEHOUSE_PASS_STORE` when set, so the seat clones of a repository
  share it (`deployment/FR-410`). Skips, durations, steady files and the
  scan cache sit beside it under the same name prefix.
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.Settings

  @samples 5

  def default(root, settings \\ nil) do
    case (settings || Settings.get(root)).store do
      "/" <> _ = store ->
        Path.expand(store)

      "~" ->
        home()

      "~/" <> rest ->
        Path.expand(rest, home())

      store ->
        root |> store_root() |> Path.join(store)
    end
  end

  defp store_root(root) do
    case Gatehouse.Config.env("GATEHOUSE_PASS_STORE") do
      dir when is_binary(dir) and dir != "" ->
        Path.expand(dir)

      _unset ->
        {dir, 0} = System.cmd("git", ["rev-parse", "--git-common-dir"], cd: root)
        dir |> String.trim() |> Path.expand(root)
    end
  end

  defp home, do: Gatehouse.Config.env("HOME") || System.user_home!()

  @doc "The directory or file named `suffix` beside `store`, under its name prefix."
  def beside(store, suffix) do
    prefix = store |> Path.basename() |> String.replace_suffix("-passes", "")
    Path.join(Path.dirname(store), "#{prefix}-#{suffix}")
  end

  def record(store, key) do
    File.mkdir_p!(store)
    File.touch!(Path.join(store, key))
  end

  def passed?(store, key), do: File.regular?(Path.join(store, key))

  @doc "Records `env` as the environment of the last pass of the test file at `path`, beside `store` (`testing/FR-1500`)."
  def record_environment(store, path, env) do
    dir = beside(store, "environments")
    File.mkdir_p!(dir)
    name = environment_name(path)
    tmp = Path.join(dir, ".#{name}.#{Gatehouse.TempPath.unique()}")
    File.write!(tmp, :erlang.term_to_binary(env))
    File.rename!(tmp, Path.join(dir, name))
  end

  @doc "The environment recorded with the last pass of the test file at `path`, or `nil`."
  def environment(store, path) do
    case File.read(Path.join(beside(store, "environments"), environment_name(path))) do
      {:ok, binary} -> :erlang.binary_to_term(binary, [:safe])
      {:error, _} -> nil
    end
  end

  defp environment_name(path), do: Base.encode16(:crypto.hash(:sha256, path), case: :lower)

  @doc "Removes the pass of `key` from `store`, if it has one."
  def forget(store, key), do: File.rm(Path.join(store, key))

  @doc """
  Records `key` as a file every test of which the run excluded or skipped,
  beside `store`: not a pass, so never a closure miss.
  """
  def record_skip(store, key), do: record(skipped_dir(store), key)

  def skipped?(store, key), do: passed?(skipped_dir(store), key)

  @doc "The whole-file skips beside `store`."
  def skipped_dir(store), do: beside(store, "skipped")

  @doc """
  Records that `part` (`"plain"` or `"global"`) of the test file at `path`
  failed in its last run, beside `store` (`testing/FR-1073`). The record is
  by path, not by key: the fix changes the key. One file per part, so the
  two lanes of a split file never overwrite each other.
  """
  def record_failure(store, path, part), do: record(failed_dir(store), failure(path, part))

  @doc "Removes the failure record of `part` of `path`, after that part passed."
  def clear_failure(store, path, part) do
    File.rm(Path.join(failed_dir(store), failure(path, part)))
    :ok
  end

  @doc "Whether any part of the test file at `path` failed in its last run."
  def failed?(store, path),
    do: Enum.any?(~w(plain global), &passed?(failed_dir(store), failure(path, &1)))

  defp failed_dir(store), do: beside(store, "failed")

  defp failure(path, part),
    do: Base.encode16(:crypto.hash(:sha256, path), case: :lower) <> "." <> part

  @timed [:plain, :machine_global, :lane, :tests, :prediction]

  @doc """
  Records `test`'s wall time under `tier` (`:machine_global`, `:lane` or
  `:plain`), keeping its last #{@samples}, one file per test and tier beside
  `store`, so lanes finishing together never overwrite each other. A tuple
  sample (a `:prediction` row, `Gatehouse.Tests.Prediction`) is kept the same way.
  A sample of no known shape for `tier` is not recorded: `:skipped`.
  """
  def record_duration(store, test, tier, ms, factor \\ :load) do
    if known_value?(tier, ms), do: write_duration(store, test, tier, ms, factor), else: :skipped
  end

  defp write_duration(store, test, tier, ms, factor) do
    dir = durations_dir(store)
    factor = if tier in @timed, do: factor_of(factor)
    sample = if factor, do: {:at_load, ms, factor}, else: ms
    File.mkdir_p!(dir)
    path = Path.join(dir, row_name(test, tier))

    kept =
      if is_integer(ms) or is_tuple(ms),
        do: [sample | samples(path)] |> Enum.take(@samples) |> retire(),
        else: sample

    Gatehouse.AtomicFile.write!(path, :erlang.term_to_binary({test, tier, kept}))
  end

  defp row_name(test, tier),
    do: :sha256 |> :crypto.hash("#{tier}:#{test}") |> Base.encode16(case: :lower)

  @doc """
  `%{test => DateTime}`, when each row under `tier` last took a sample: the
  time of its newest sample, which the rows do not carry themselves.
  """
  @spec written(Path.t(), atom()) :: %{String.t() => DateTime.t()}
  def written(store, tier) do
    dir = durations_dir(store)

    for {test, _kept} <- rows(store, tier),
        {:ok, %{mtime: mtime}} <- [File.stat(Path.join(dir, row_name(test, tier)), time: :posix)],
        into: %{},
        do: {test, DateTime.from_unix!(mtime)}
  end

  defp samples(path) do
    case File.read(path) do
      {:ok, binary} ->
        case :erlang.binary_to_term(binary) do
          {_test, _tier, kept} when is_list(kept) -> kept
          {_test, _tier, kept} when is_integer(kept) -> [kept]
          {_test, _tier, kept} when is_tuple(kept) -> [kept]
          _other -> []
        end

      {:error, _} ->
        []
    end
  end

  defp typical(kept) when is_list(kept), do: kept |> median()
  defp typical(kept), do: kept

  defp median(values), do: values |> Enum.sort() |> Enum.at(div(length(values), 2))

  defp factor_of(:load), do: load_factor()
  defp factor_of(factor), do: factor

  @doc """
  The load factor now: the one-minute load over the seat's CPUs, at least 1,
  and 1 where the load cannot be read (`testing/FR-1361`).
  """
  @spec load_factor() :: float()
  def load_factor do
    case Gatehouse.HeavyRun.Seat.one_minute() do
      nil -> 1.0
      load -> max(load / Gatehouse.HeavyRun.Seat.load_cpus(), 1.0)
    end
  end

  # A row that holds a factored sample ignores its unfactored ones.
  defp retire(kept) do
    case Enum.filter(kept, &match?({:at_load, _, _}, &1)) do
      [] -> kept
      factored -> factored
    end
  end

  defp normal({:at_load, value, factor}), do: scale(value, factor)
  defp normal(sample), do: sample

  defp scale(ms, factor) when is_integer(ms), do: round(ms / factor)
  defp scale({base, predicted, actual}, factor), do: {base, predicted, round(actual / factor)}

  defp scale(times, factor) when is_map(times),
    do: Map.new(times, fn {k, ms} -> {k, round(ms / factor)} end)

  @doc "`%{test => ms}`, the median of each file's recorded wall times, each divided by its load factor, under `tier`."
  def durations(store, tier),
    do: store |> samples(tier) |> Map.new(fn {test, kept} -> {test, typical(kept)} end)

  @doc """
  `%{test => [{raw, factor}]}`, each row's kept times as recorded with the
  factor each ran under (1.0 for one recorded without), newest first.
  """
  def raw(store, tier) do
    for {test, kept} <- rows(store, tier), into: %{} do
      {test,
       for sample <- retire(List.wrap(kept)) do
         case sample do
           {:at_load, value, factor} -> {value, factor}
           value -> {value, 1.0}
         end
       end}
    end
  end

  @doc """
  `%{test => samples}`, each row's kept samples under `tier`, newest first,
  divided by their load factors. A sample of no known shape for `tier`, such
  as one another tree's code wrote into a shared store, is absent, and so is a
  row left with none.
  """
  def samples(store, tier) do
    for {test, kept} <- rows(store, tier), into: %{} do
      {test, if(is_list(kept), do: kept |> retire() |> Enum.map(&normal/1), else: normal(kept))}
    end
  end

  defp rows(store, tier) do
    dir = durations_dir(store)

    case File.ls(dir) do
      {:ok, names} ->
        for name <- names,
            not String.starts_with?(name, "."),
            {:ok, binary} <- [File.read(Path.join(dir, name))],
            {test, ^tier, kept} <- [:erlang.binary_to_term(binary)],
            {:ok, kept} <- [known(tier, kept)],
            into: %{},
            do: {test, kept}

      {:error, _} ->
        %{}
    end
  end

  defp known(tier, kept) when is_list(kept) do
    case Enum.filter(kept, &known_sample?(tier, &1)) do
      [] -> :absent
      known -> {:ok, known}
    end
  end

  defp known(tier, kept), do: if(known_sample?(tier, kept), do: {:ok, kept}, else: :absent)

  defp known_sample?(tier, {:at_load, value, factor}) when is_number(factor) and factor > 0,
    do: known_value?(tier, value)

  defp known_sample?(tier, value), do: known_value?(tier, value)

  defp known_value?(:tests, times) when is_map(times),
    do: Enum.all?(times, fn {_name, ms} -> is_integer(ms) end)

  defp known_value?(:prediction, {base, predicted, actual}),
    do: is_integer(base) and is_integer(predicted) and is_integer(actual)

  defp known_value?(tier, ms) when tier not in [:tests, :prediction], do: is_integer(ms)
  defp known_value?(_tier, _other), do: false

  @doc "Records the wall time of each of `file`'s tests, `%{name => ms}`, beside its file time."
  def record_test_durations(store, file, times, factor \\ :load) when is_map(times),
    do: record_duration(store, file, :tests, times, factor)

  @doc "`%{\"file name\" => ms}`, the last recorded wall time of each test."
  def test_durations(store) do
    for {file, times} <- durations(store, :tests),
        {name, ms} <- times,
        into: %{},
        do: {"#{file} #{name}", ms}
  end

  defp durations_dir(store), do: beside(store, "durations")

  @doc "The failed keys that already have a recorded pass: closure misses."
  def misses(store, failed_keys), do: Enum.filter(failed_keys, &passed?(store, &1))

  @key_name ~r/\A[A-Za-z0-9_-][A-Za-z0-9_.-]*\z/

  @doc """
  Copies into `store` each pass `source` holds that `store` lacks, reading
  `source` and never writing it (`testing/FR-2079`), under the time `source`
  recorded it, so two stores reading each other still prune it. `source` is a
  directory, or `HOST:PATH` read over ssh. `{:ok, merged}`, or `{:unreachable, why}`
  when it cannot be listed.
  """
  @spec merge_shared(Path.t(), String.t()) ::
          {:ok, non_neg_integer()} | {:unreachable, String.t()}
  def merge_shared(store, source) do
    with {:ok, keys} <- shared_keys(source) do
      fresh = for {key, _at} = row <- keys, key =~ @key_name, not passed?(store, key), do: row
      File.mkdir_p!(store)
      Enum.each(fresh, fn {key, at} -> File.touch!(Path.join(store, key), at) end)
      {:ok, length(fresh)}
    end
  end

  defp shared_keys(source) do
    case Regex.run(~r{\A([^/~:][^:]*):(.+)\z}, source) do
      [_, host, path] -> remote_keys(host, path)
      nil -> local_keys(Path.expand(source))
    end
  end

  defp local_keys(dir) do
    case File.ls(dir) do
      {:ok, names} ->
        stats = Enum.map(names, &{&1, File.stat(Path.join(dir, &1), time: :posix)})
        {:ok, for({name, {:ok, %{type: :regular, mtime: at}}} <- stats, do: {name, at})}

      {:error, reason} ->
        {:unreachable, "#{dir}: #{:file.format_error(reason)}"}
    end
  end

  defp remote_keys(host, path) do
    list = "find #{path}/ -maxdepth 1 -type f -printf '%Ts %f\\n'"
    ssh = ~S(exec ssh -o BatchMode=yes -o ConnectTimeout=5 "$@" < /dev/null)

    case System.cmd("sh", ["-c", ssh, "sh", host, list],
           env: Gatehouse.Config.child_env(),
           stderr_to_stdout: true
         ) do
      {out, 0} -> {:ok, out |> String.split("\n", trim: true) |> Enum.flat_map(&timed_key/1)}
      {out, _} -> {:unreachable, "#{host}:#{path}: #{String.trim(out)}"}
    end
  end

  defp timed_key(line) do
    with [at, key] <- String.split(line, " ", parts: 2),
         {at, ""} <- Integer.parse(at),
         do: [{key, at}],
         else: (_ -> [])
  end

  @doc "Removes keys recorded more than `days` days ago; returns how many."
  def prune(store, days) do
    cutoff = System.os_time(:second) - days * 86_400

    store
    |> File.ls()
    |> case do
      {:ok, keys} -> keys
      {:error, _} -> []
    end
    |> Enum.filter(fn key ->
      path = Path.join(store, key)

      with {:ok, %File.Stat{mtime: mtime}} <- File.stat(path, time: :posix),
           true <- mtime < cutoff do
        File.rm(path) == :ok
      else
        _ -> false
      end
    end)
    |> length()
  end
end
