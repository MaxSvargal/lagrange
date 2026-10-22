defmodule Gatehouse.Tests.Store do
  @moduledoc """
  Recorded passes: one empty file per passing key, under the git common
  directory so every worktree shares it. The directory is `tests: [store:]`
  in `.gatehouse.exs`; skips, durations, steady files and the scan cache sit
  beside it under the same name prefix.
  """

  alias Gatehouse.Tests.Settings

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

  @doc """
  Records `key` as a file every test of which the run excluded or skipped,
  beside `store`: not a pass, so never a closure miss.
  """
  def record_skip(store, key), do: record(skipped_dir(store), key)

  def skipped?(store, key), do: passed?(skipped_dir(store), key)

  @doc "The whole-file skips beside `store`."
  def skipped_dir(store), do: beside(store, "skipped")

  @doc """
  Records `test`'s last wall time under `tier` (`:machine_global`, `:lane`
  or `:plain`), one file per test and tier beside `store`, so lanes finishing
  together never overwrite each other.
  """
  def record_duration(store, test, tier, ms) do
    dir = durations_dir(store)
    File.mkdir_p!(dir)
    name = :sha256 |> :crypto.hash("#{tier}:#{test}") |> Base.encode16(case: :lower)
    tmp = Path.join(dir, ".#{name}.#{System.unique_integer([:positive])}")
    File.write!(tmp, :erlang.term_to_binary({test, tier, ms}))
    File.rename!(tmp, Path.join(dir, name))
  end

  @doc "`%{test => ms}`, the last recorded wall time of each file under `tier`."
  def durations(store, tier) do
    dir = durations_dir(store)

    case File.ls(dir) do
      {:ok, names} ->
        for name <- names,
            not String.starts_with?(name, "."),
            {:ok, binary} <- [File.read(Path.join(dir, name))],
            {test, ^tier, ms} <- [:erlang.binary_to_term(binary)],
            into: %{},
            do: {test, ms}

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
