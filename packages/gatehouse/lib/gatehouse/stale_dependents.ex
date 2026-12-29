defmodule Gatehouse.StaleDependents do
  @moduledoc """
  Marks for a clean rebuild each built dependency compiled against another
  lock entry of a dependency it has at any depth, the way
  `mix deps.get` marks the dependents of what it fetches. Mix rebuilds a
  dependency whose own lock entry moved and keeps the builds that depend on
  it, so a lock moved by git, or a build seeded from another checkout, keeps
  code compiled against the old version.

  Each build it finds current gets a stamp of the lock entries below it,
  kept beside Mix's own manifest so a copied build carries it. A build
  without a stamp is current when its app file is no older than those of
  the dependencies below it.
  """
  @moduledoc tier: :extension

  @manifest ".mix/compile.elixir_scm"
  @stamp ".mix/gatehouse.deps_lock"

  @doc "Marks the stale dependents in each build under `root` and its `packages/*`; the build directories marked."
  @spec mark(Path.t()) :: [Path.t()]
  def mark(root) do
    lockfile = Path.join(root, "mix.lock")

    if File.regular?(lockfile) do
      lock = Mix.Dep.Lock.read(lockfile)

      ["_build/*/lib", "packages/*/_build/*/lib"]
      |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
      |> Enum.flat_map(&mark_lib(&1, lock))
    else
      []
    end
  end

  @doc "Marks the stale dependents in the build directory `lib` against `lock`; the build directories marked."
  @spec mark_lib(Path.t(), map()) :: [Path.t()]
  def mark_lib(lib, lock) do
    below = below(lock, lib)
    states = Map.new(lock, fn {app, entry} -> {app, state(dir(lib, app), entry)} end)

    built = for {app, {:built, mtime}} <- states, into: %{}, do: {app, mtime}

    stale =
      for {app, mtime} <- built,
          stale?(dir(lib, app), digest(lock, below[app]), below[app], states, mtime),
          into: MapSet.new(),
          do: app

    stale = spread(stale, built, below)

    for {app, _} <- built,
        app not in stale,
        stamp = Path.join(dir(lib, app), @stamp),
        digest = digest(lock, below[app]),
        File.read(stamp) != {:ok, digest},
        do: File.write!(stamp, digest)

    for app <- Enum.sort(stale) do
      dir = dir(lib, app)
      Enum.each([@manifest, @stamp], &File.rm(Path.join(dir, &1)))
      dir
    end
  end

  defp dir(lib, app), do: Path.join(lib, to_string(app))

  defp state(dir, entry) do
    manifest = Path.join(dir, @manifest)

    with true <- File.dir?(dir),
         {:ok, binary} <- File.read(manifest),
         {_vsn, _elixir, _scm, ^entry} <- safe_term(binary) do
      {:built, app_mtime(dir)}
    else
      false -> :absent
      _ -> :due
    end
  end

  defp app_mtime(dir) do
    case Path.wildcard(Path.join(dir, "ebin/*.app")) do
      [app | _] -> File.stat!(app, time: :posix).mtime
      [] -> 0
    end
  end

  defp safe_term(binary) do
    :erlang.binary_to_term(binary, [:safe])
  rescue
    ArgumentError -> nil
  end

  defp stale?(dir, digest, below, states, built) do
    case File.read(Path.join(dir, @stamp)) do
      {:ok, ^digest} -> false
      {:ok, _other} -> true
      {:error, _} -> Enum.any?(below, &newer?(states[&1], built))
    end
  end

  defp spread(stale, built, below) do
    above = for {app, _} <- built, Enum.any?(below[app], &(&1 in stale)), into: stale, do: app
    if MapSet.equal?(above, stale), do: stale, else: spread(above, built, below)
  end

  defp newer?(:due, _built), do: true
  defp newer?({:built, mtime}, built), do: mtime > built
  defp newer?(_state, _built), do: false

  defp digest(lock, apps) do
    apps
    |> Enum.sort()
    |> Enum.map(&{&1, lock[&1]})
    |> :erlang.term_to_binary()
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  @doc false
  # The dependencies the lock entry of a Hex package names. A git entry names
  # none, so a git dependency reads the applications of its built `.app` file.
  @spec reads(atom(), tuple(), Path.t()) :: [atom()]
  def reads(_app, {:hex, _, _, _, _, deps, _, _}, _lib) when is_list(deps),
    do: for({dep, _, _} <- deps, do: dep)

  def reads(app, _entry, lib) do
    file = Path.join(dir(lib, app), "ebin/#{app}.app")

    case :file.consult(String.to_charlist(file)) do
      {:ok, [{:application, ^app, props}]} -> Keyword.get(props, :applications, [])
      _ -> []
    end
  end

  defp below(lock, lib) do
    direct =
      Map.new(lock, fn {app, entry} ->
        {app, app |> reads(entry, lib) |> Enum.filter(&is_map_key(lock, &1))}
      end)

    Map.new(direct, fn {app, _} -> {app, closure(direct, direct[app], MapSet.new())} end)
  end

  defp closure(_direct, [], seen), do: MapSet.to_list(seen)

  defp closure(direct, [app | rest], seen) do
    if app in seen,
      do: closure(direct, rest, seen),
      else: closure(direct, Map.get(direct, app, []) ++ rest, MapSet.put(seen, app))
  end
end
