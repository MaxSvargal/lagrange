defmodule Gatehouse.Tests.DepBuilds do
  @moduledoc """
  Marks for rebuild each fetched dependency in a package's own build that was
  compiled against another build of a dependency it reads, which `mix
  deps.get` and `mix deps.update` mark only in the root build, and each one
  whose build lost a beam its app file names (`testing/FR-1731`).
  """

  @scm_manifest ".mix/compile.elixir_scm"

  @doc """
  Before a `mix compile` in `dir` with `env`: removes the SCM manifest of
  each dependency in the build it writes whose own lock entry, or one of a
  dependency it reads, changed since it compiled, whose dependency compiled
  after it, or whose `ebin` lacks a module its `.app` names, under the
  nearest `mix.lock`. Mix trusts a current stamp and never compiles such a
  dependency again on its own. It waits for Mix's lock on that build, so it
  never marks a dependency another `mix` is compiling there. Returns the apps
  marked, by lib directory.
  """
  def mark_stale(dir, env) do
    case lockfile(Path.expand(dir)) do
      nil ->
        %{}

      lockfile ->
        lock = Mix.Dep.Lock.read(lockfile)

        for lib <- lib_dirs(dir, env),
            into: %{},
            do: {lib, locked(lib, fn -> mark_lib(lib, lock) end)}
    end
  end

  # Mix compiles a build's dependencies and rechecks them under this lock; a
  # manifest removed in between fails that recheck.
  defp locked(lib, fun),
    do: Mix.Project.with_build_lock([deps_build_path: Path.dirname(lib)], fun)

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

    torn = for {app, {:ok, _at}} <- built, torn?(Path.join(lib, Atom.to_string(app))), do: app

    stale = dependents(changed ++ behind ++ torn, reads) -- changed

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

  # A stamped build whose `.app` names a module with no beam beside it: a
  # rebuild stopped half way. A build with no readable `.app` is left alone.
  defp torn?(dir) do
    ebin = Path.join(dir, "ebin")
    app = Path.basename(dir)

    with {:ok, [{:application, _name, props}]} <-
           :file.consult(String.to_charlist(Path.join(ebin, app <> ".app"))),
         modules when is_list(modules) <- props[:modules],
         {:ok, files} <- File.ls(ebin) do
      present = MapSet.new(files)
      Enum.any?(modules, &(not MapSet.member?(present, Atom.to_string(&1) <> ".beam")))
    else
      _ -> false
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
