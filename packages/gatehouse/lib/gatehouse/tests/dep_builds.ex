defmodule Gatehouse.Tests.DepBuilds do
  @moduledoc """
  Marks for rebuild each fetched dependency in a package's own build that was
  compiled against another build of a dependency it reads, which `mix
  deps.get` and `mix deps.update` mark only in the root build.
  """

  @scm_manifest ".mix/compile.elixir_scm"

  @doc """
  Before a `mix compile` in `dir` with `env`: removes the SCM manifest of
  each dependency in the build it writes whose own lock entry, or one of a
  dependency it reads, changed since it compiled, or whose dependency compiled
  after it, under the nearest `mix.lock`. Returns the apps marked, by lib
  directory.
  """
  def mark_stale(dir, env) do
    case lockfile(Path.expand(dir)) do
      nil ->
        %{}

      lockfile ->
        lock = Mix.Dep.Lock.read(lockfile)
        for lib <- lib_dirs(dir, env), into: %{}, do: {lib, mark_lib(lib, lock)}
    end
  end

  defp lockfile(dir) do
    path = Path.join(dir, "mix.lock")

    cond do
      File.regular?(path) -> path
      Path.dirname(dir) == dir -> nil
      true -> lockfile(Path.dirname(dir))
    end
  end

  defp lib_dirs(dir, env) do
    case List.keyfind(env, "MIX_BUILD_PATH", 0) do
      {_, path} when is_binary(path) ->
        [Path.join(Path.expand(path, dir), "lib")]

      _ ->
        base =
          case List.keyfind(env, "MIX_BUILD_ROOT", 0) do
            {_, base} when is_binary(base) -> base
            _ -> "_build"
          end

        dir |> Path.expand() |> Path.join(base) |> Path.join("*/lib") |> Path.wildcard()
    end
  end

  defp mark_lib(lib, lock) do
    built =
      for {app, entry} <- lock,
          File.dir?(Path.join(lib, Atom.to_string(app))),
          into: %{},
          do: {app, built(lib, app, entry)}

    reads = for {app, entry} <- lock, Map.has_key?(built, app), into: %{}, do: {app, reads(entry)}

    changed = for {app, :changed} <- built, do: app

    behind =
      for {app, {:ok, at}} <- built,
          Enum.any?(reads[app], &match?({:ok, later} when later > at, built[&1])),
          do: app

    stale = dependents(changed ++ behind, reads) -- changed

    for app <- stale do
      File.rm(Path.join([lib, Atom.to_string(app), @scm_manifest]))
    end

    Enum.sort(stale)
  end

  defp built(lib, app, entry) do
    path = Path.join([lib, Atom.to_string(app), @scm_manifest])

    with {:ok, binary} <- File.read(path),
         {_vsn, _elixir, _scm, ^entry} <- safe_term(binary),
         {:ok, %File.Stat{mtime: at}} <- File.stat(path, time: :posix) do
      {:ok, at}
    else
      _ -> :changed
    end
  end

  defp safe_term(binary) do
    :erlang.binary_to_term(binary, [:safe])
  rescue
    ArgumentError -> nil
  end

  defp reads(entry) when is_tuple(entry) and tuple_size(entry) >= 6 do
    case elem(entry, 5) do
      deps when is_list(deps) -> for {app, _req, _opts} <- deps, do: app
      _ -> []
    end
  end

  defp reads(_entry), do: []

  defp dependents(seeds, reads) do
    parents = for {app, deps} <- reads, Enum.any?(deps, &(&1 in seeds)), do: app
    new = parents -- seeds
    if new == [], do: Enum.uniq(seeds), else: dependents(seeds ++ new, reads)
  end
end
