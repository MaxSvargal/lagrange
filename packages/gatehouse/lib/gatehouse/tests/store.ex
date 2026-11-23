defmodule Gatehouse.Tests.Store do
  @moduledoc """
  Recorded passes: one empty file per passing key, under the git common
  directory so every worktree shares it. The directory is `tests: [store:]`
  in `.gatehouse.exs`; skips, durations, steady files and the scan cache sit
  beside it under the same name prefix.
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.Settings

  @samples 5

  def default(root, settings \\ nil) do
    settings = settings || Settings.get(root)
    {dir, 0} = System.cmd("git", ["rev-parse", "--git-common-dir"], cd: root)
    dir |> String.trim() |> Path.expand(root) |> Path.join(settings.store)
  end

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
    tmp = Path.join(dir, ".#{name}.#{System.unique_integer([:positive])}")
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

  @doc """
  Records `test`'s wall time under `tier` (`:machine_global`, `:lane` or
  `:plain`), keeping its last #{@samples}, one file per test and tier beside
  `store`, so lanes finishing together never overwrite each other. A tuple
  sample (a `:prediction` row, `Gatehouse.Tests.Prediction`) is kept the same way.
  """
  def record_duration(store, test, tier, ms) do
    dir = durations_dir(store)
    File.mkdir_p!(dir)
    name = :sha256 |> :crypto.hash("#{tier}:#{test}") |> Base.encode16(case: :lower)
    path = Path.join(dir, name)

    kept =
      if is_integer(ms) or is_tuple(ms), do: Enum.take([ms | samples(path)], @samples), else: ms

    tmp = Path.join(dir, ".#{name}.#{System.unique_integer([:positive])}")
    File.write!(tmp, :erlang.term_to_binary({test, tier, kept}))
    File.rename!(tmp, path)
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

  defp typical(kept) when is_list(kept),
    do: kept |> Enum.sort() |> Enum.at(div(length(kept), 2))

  defp typical(kept), do: kept

  @doc "`%{test => ms}`, the median of each file's recorded wall times under `tier`."
  def durations(store, tier),
    do: store |> samples(tier) |> Map.new(fn {test, kept} -> {test, typical(kept)} end)

  @doc "`%{test => samples}`, each row's kept samples under `tier`, newest first."
  def samples(store, tier) do
    dir = durations_dir(store)

    case File.ls(dir) do
      {:ok, names} ->
        for name <- names,
            not String.starts_with?(name, "."),
            {:ok, binary} <- [File.read(Path.join(dir, name))],
            {test, ^tier, kept} <- [:erlang.binary_to_term(binary)],
            into: %{},
            do: {test, kept}

      {:error, _} ->
        %{}
    end
  end

  @doc "Records the wall time of each of `file`'s tests, `%{name => ms}`, beside its file time."
  def record_test_durations(store, file, times) when is_map(times),
    do: record_duration(store, file, :tests, times)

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
