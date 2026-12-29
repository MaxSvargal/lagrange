defmodule Lagrange.Loop.Warm do
  @moduledoc """
  The warm seed of one lock key (`coding-loop/FR-446`): under
  `<warm>/<key>/` the `deps/` of a prepared checkout and the dependency
  apps of its `_build/<env>/lib` and of each package's, each package's under
  its own key (`coding-loop/FR-1600`), for each env a turn compiles, `test`
  and `dev`, a dependency's in-tree packages among the apps
  (`coding-loop/FR-1902`), and a `COMPLETE` file written last, by
  rename, naming the key, the checkout it was taken from and the size of
  every file. A seed without `COMPLETE`, or whose files do not match it, is
  never read and is built again.

  The key of a checkout or a commit hashes `mix.lock`, the Elixir version,
  the OTP release and `MIX_ENV`, no config file: Mix rebuilds a dependency
  whose compile-time config moved (`:envoutdated`). One writer
  builds a key at a time, under a `flock(1)` of `<warm>/<key>.lock`; a
  second writer waits for it, then finds `COMPLETE` and stops.
  `prune/3` keeps the 3 newest keys and drops a key unused for 7 days,
  never the key of a live slot.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.DepsCache
  alias Lagrange.Loop.{Git, ServiceUnit}

  @complete "COMPLETE"
  @used "USED"
  @configs "CONFIGS"
  @stamp "_build/SEED"
  @env "test"
  @envs ["test", "dev"]
  @keep 3
  @unused_days 7
  @lock_ms 86_400_000
  @wait_ms 2_000

  @doc """
  The key of the lock bytes `lock` and the config files `configs` (`[{name,
  bytes}]`); `:elixir`, `:otp` and `:env` default to this runtime and `test`.
  """
  @spec key(binary(), [{String.t(), binary()}], keyword()) :: String.t()
  def key(lock, configs, opts \\ []) do
    lock = String.trim(lock)
    deps = locked(lock)

    named =
      for {name, bytes} <- Enum.sort(configs),
          configures?(bytes, deps),
          do: [name, 0, String.trim(bytes), 0]

    [
      lock,
      0,
      opts[:elixir] || System.version(),
      0,
      opts[:otp] || to_string(:erlang.system_info(:otp_release)),
      0,
      opts[:env] || @env,
      0 | named
    ]
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  @doc "The key of the checkout at `dir` as its files stand."
  @spec key_of_dir(Path.t(), keyword()) :: String.t() | nil
  def key_of_dir(dir, opts \\ []), do: key_of_package(dir, "", opts)

  @doc """
  The key of the package `rel` of the checkout at `dir` (`coding-loop/FR-1600`):
  its own `mix.lock`, else the checkout's.
  """
  @spec key_of_package(Path.t(), String.t(), keyword()) :: String.t() | nil
  def key_of_package(dir, rel, opts \\ []) do
    pkg = Path.join(dir, rel)
    lock = if File.regular?(Path.join(pkg, "mix.lock")), do: pkg, else: dir

    case File.read(Path.join(lock, "mix.lock")) do
      {:ok, bytes} -> key(bytes, [], opts)
      {:error, _} -> nil
    end
  end

  # The package directories of the checkout at `dir`, relative.
  defp packages(dir) do
    for file <- Path.wildcard(Path.join(dir, "{apps,packages}/*/mix.exs")),
        do: Path.relative_to(Path.dirname(file), dir)
  end

  @doc "The key of `commit` of the repository at `repo`, read from git."
  @spec key_of_commit(Path.t(), String.t(), keyword()) :: String.t() | nil
  def key_of_commit(repo, commit, opts \\ []) do
    case Git.run(repo, ["show", "#{commit}:mix.lock"]) do
      {:ok, lock} -> key(lock, [], opts)
      _ -> nil
    end
  end

  # `Git.run/3` trims its output, so `key/3` hashes trimmed bytes from a file too.
  defp locked(lock) do
    ~r/^\s*"([a-z0-9_]+)":/m |> Regex.scan(lock) |> Enum.map(fn [_, n] -> n end)
  end

  defp configures?(bytes, deps),
    do: Enum.any?(deps, &Regex.match?(~r/\bconfig\s*\(?\s*:#{&1}\b/, bytes))

  @doc "The seed directory of `key` under `warm`."
  @spec dir(Path.t(), String.t()) :: Path.t()
  def dir(warm, key), do: Path.join(warm, key)

  @doc """
  The seed of `key` when whole: `{:ok, %{dir, source}}`, its files matching
  the sizes `COMPLETE` names; else `:none` (absent or half-written) or
  `:damaged`.
  """
  @spec seed(Path.t(), String.t()) :: {:ok, map()} | :none | :damaged
  def seed(warm, key) do
    dir = dir(warm, key)

    case File.read(Path.join(dir, @complete)) do
      {:ok, text} ->
        case parse(text) do
          {^key, source, manifest} ->
            if Enum.all?(manifest, fn {rel, size} -> size?(Path.join(dir, rel), size) end),
              do: {:ok, %{dir: dir, source: source}},
              else: :damaged

          _ ->
            :damaged
        end

      {:error, _} ->
        :none
    end
  end

  defp size?(path, size), do: match?({:ok, %File.Stat{size: ^size}}, File.lstat(path))

  defp parse(text) do
    case String.split(text, "\n", trim: true) do
      ["key " <> key, "source " <> source | rest] ->
        manifest =
          for line <- rest,
              [_, size, rel] <- [Regex.run(~r/^(\d+) (.+)$/, line)],
              do: {rel, String.to_integer(size)}

        {key, source, manifest}

      _ ->
        :bad
    end
  end

  @doc """
  Makes sure the seed of `key` is whole, `build` (`fn seed_dir -> :ok |
  {:error, term} end`) filling it when not, one writer per key: `:present`,
  `:built` or `{:error, reason}`. A writer that finds the key's lock held
  waits for it (`:sleep`, `fn ms -> any end`, a test's seam) and reads again.
  """
  @spec ensure(Path.t(), String.t(), (Path.t() -> :ok | {:error, term()}), keyword()) ::
          :present | :built | {:error, term()}
  def ensure(warm, key, build, opts \\ []) do
    if match?({:ok, _}, seed(warm, key)) do
      :present
    else
      File.mkdir_p!(warm)

      holding(dir(warm, key) <> ".lock", opts, fn ->
        if match?({:ok, _}, seed(warm, key)), do: :present, else: build(warm, key, build)
      end)
    end
  end

  defp holding(lock, opts, fun) do
    case take_lock(lock) do
      :ok ->
        try do
          fun.()
        after
          release_lock(lock)
        end

      :busy ->
        (opts[:sleep] || (&Process.sleep/1)).(opts[:wait_ms] || @wait_ms)
        holding(lock, opts, fun)
    end
  end

  defp build(warm, key, build) do
    dir = dir(warm, key)
    File.rm_rf!(dir)
    File.mkdir_p!(dir)

    case build.(dir) do
      :ok ->
        touch(dir)
        :built

      {:error, _} = error ->
        File.rm_rf(dir)
        error
    end
  end

  @doc """
  Fills the seed directory `seed` from the prepared checkout `source`: its
  `deps/` and, for each dependency there and each package a dependency holds
  in its tree, `_build/<env>/lib/<dep>` of every env in `:envs` (default
  `test` and `dev`, `coding-loop/FR-1902`), links kept as links; the
  same apps of each package's `_build/<env>/lib` with the package's key in
  `<package>/KEY` (`coding-loop/FR-1600`); then writes `COMPLETE` by
  rename, last.
  """
  @spec fill(Path.t(), Path.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def fill(seed, source, key, opts \\ []) do
    envs = opts[:envs] || @envs
    deps = Path.join(source, "deps")

    if File.dir?(deps) do
      :ok = Gatehouse.Tree.clone(deps, Path.join(seed, "deps"))
      names = dep_apps(deps)

      for env <- envs,
          do:
            keep_libs(
              Path.join(source, "_build/#{env}/lib"),
              Path.join(seed, "_build/#{env}/lib"),
              names
            )

      for rel <- packages(source),
          pkey = key_of_package(source, rel),
          pkey != nil,
          Enum.flat_map(
            envs,
            &keep_libs(
              Path.join([source, rel, "_build", &1, "lib"]),
              Path.join([seed, rel, "_build", &1, "lib"]),
              names
            )
          ) != [],
          do: File.write!(Path.join([seed, rel, "KEY"]), pkey)

      if configs = opts[:configs], do: File.write!(Path.join(seed, @configs), configs)
      seal(seed, source, key, opts[:failed] || [])
    else
      {:error, "#{source} holds no deps/"}
    end
  end

  # The dependency apps of `deps`: each dependency and each package of a
  # dependency's own tree, a git dependency's path apps (`coding-loop/FR-1902`).
  defp dep_apps(deps) do
    nested =
      for file <- Path.wildcard(Path.join(deps, "*/{apps,packages}/*/mix.exs")),
          do: file |> Path.dirname() |> Path.basename()

    Enum.uniq(File.ls!(deps) ++ nested)
  end

  # Copies the apps of `from` named in `names` to `into`; the names copied.
  defp keep_libs(from, into, names) do
    for dep <- names, File.dir?(Path.join(from, dep)) do
      File.mkdir_p!(into)
      File.cp_r!(Path.join(from, dep), Path.join(into, dep))
      dep
    end
  end

  defp seal(seed, source, key, failed) do
    sizes =
      for rel <- files(seed), rel not in [@complete, @used] do
        {:ok, %File.Stat{size: size}} = File.lstat(Path.join(seed, rel))
        {size, rel}
      end

    Gatehouse.AtomicFile.write!(
      Path.join(seed, @complete),
      [
        "key #{key}\nsource #{source}\n",
        for({size, rel} <- sizes, do: "#{size} #{rel}\n"),
        "bytes #{sizes |> Enum.map(&elem(&1, 0)) |> Enum.sum()}\n",
        for(rel <- failed, do: "FAILED #{rel}\n")
      ]
    )
  end

  @doc "The total bytes the `COMPLETE` of the seed at `dir` names, `0` when it names none."
  @spec bytes(Path.t()) :: non_neg_integer()
  def bytes(dir) do
    with {:ok, text} <- File.read(Path.join(dir, @complete)),
         [_, n] <- Regex.run(~r/^bytes (\d+)$/m, text) do
      String.to_integer(n)
    else
      _ -> 0
    end
  end

  # Every regular file and link under `dir`, relative, not following links.
  defp files(dir, rel \\ "") do
    path = Path.join(dir, rel)

    case File.lstat(path) do
      {:ok, %File.Stat{type: :directory}} ->
        path |> File.ls!() |> Enum.flat_map(&files(dir, Path.join(rel, &1) |> trim()))

      {:ok, _} ->
        [rel]

      _ ->
        []
    end
  end

  defp trim("/" <> rel), do: rel
  defp trim(rel), do: rel

  @doc """
  Seeds the checkout at `slot` from the whole seed of `key`: `deps/`
  hard-linked file by file (Mix does not write a fetched dependency's
  sources), `_build/<env>/lib/<dep>` copied, and each link that points into
  the seed or the checkout the seed came from pointed at its twin in `slot`
  (`testing/FR-1175`). A package's apps are copied the same way when `slot`
  holds the package at the key the seed names for it (`coding-loop/FR-1600`).
  Every env of `:envs` (default `test` and `dev`) is copied, and each path
  the copied apps' Mix manifests name in the seed or its checkout names its
  twin in `slot` (`coding-loop/FR-1903`). A build link that then resolves to
  nothing is pointed into the slot's own `deps/` (`coding-loop/FR-10191`). `:hit` when seeded, else the
  seed's state.
  """
  @spec seed_slot(Path.t(), String.t(), Path.t(), keyword()) :: :hit | :none | :damaged
  def seed_slot(warm, key, slot, opts \\ []) do
    envs = opts[:envs] || @envs
    scratch? = opts[:scratch] == true

    case seed(warm, key) do
      {:ok, %{dir: seed, source: source}} ->
        touch(seed)
        share(seed)
        roots = [seed, source]
        seed_deps(seed, slot, roots, scratch?)

        packages =
          for file <- Path.wildcard(Path.join(seed, "{apps,packages}/*/KEY")),
              rel = Path.relative_to(Path.dirname(file), seed),
              File.regular?(Path.join([slot, rel, "mix.exs"])),
              scratch? or File.read!(file) == key_of_package(slot, rel),
              do: rel

        for env <- envs, rel <- ["" | packages] do
          into = Path.join([slot, rel, "_build", env, "lib"])
          copied = copy_libs(Path.join([seed, rel, "_build", env, "lib"]), into)
          relink(into, roots, slot)
          for dep <- copied, do: relocate(Path.join(into, dep), roots, slot)
        end

        Gatehouse.OpenSpec.Warm.relink(slot)
        prune_orphans(slot, envs)
        :hit

      other ->
        other
    end
  end

  @doc """
  Clears the Mix manifest of each dependency build under `dir/_build/*/lib`
  made from another `mix.lock` entry, and of each locked dependency depending
  on one, as `mix deps.get` does for what it fetches. A `deps/` copied for the
  lock fetches nothing, so Mix would rebuild a changed dependency alone and
  keep its dependents' builds against the old one. The apps cleared.
  """
  @spec mark_stale(Path.t()) :: [String.t()]
  def mark_stale(dir) do
    lock =
      Map.new(Mix.Dep.Lock.read(Path.join(dir, "mix.lock")), fn {k, v} -> {to_string(k), v} end)

    parents =
      for {app, entry} <- lock, child <- lock_deps(entry), reduce: %{} do
        acc -> Map.update(acc, to_string(child), [app], &[app | &1])
      end

    for libs <- Path.wildcard(Path.join(dir, "_build/*/lib")),
        changed = Enum.filter(lock, fn {app, entry} -> built_from_other?(libs, app, entry) end),
        app <- with_depending(Enum.map(changed, &elem(&1, 0)), parents),
        File.rm(Path.join([libs, app, ".mix", "compile.elixir_scm"])) == :ok,
        uniq: true,
        do: app
  end

  defp lock_deps(entry) when is_tuple(entry) and tuple_size(entry) >= 6 do
    case elem(entry, 5) do
      deps when is_list(deps) -> for {app, _req, _opts} <- deps, do: app
      _ -> []
    end
  end

  defp lock_deps(_entry), do: []

  defp built_from_other?(libs, app, entry) do
    case File.read(Path.join([libs, app, ".mix", "compile.elixir_scm"])) do
      {:ok, bytes} -> match?({_, _, _, built} when built != entry, safe_term(bytes))
      {:error, _} -> false
    end
  end

  defp safe_term(bytes) do
    :erlang.binary_to_term(bytes, [:safe])
  rescue
    ArgumentError -> nil
  end

  defp with_depending(apps, parents, seen \\ MapSet.new())
  defp with_depending([], _parents, seen), do: MapSet.to_list(seen)

  defp with_depending([app | rest], parents, seen) do
    if app in seen,
      do: with_depending(rest, parents, seen),
      else: with_depending(Map.get(parents, app, []) ++ rest, parents, MapSet.put(seen, app))
  end

  # testing/FR-1109: a slot's `deps/` is a writable copy of the shared cache of its lock;
  # the scratch checkout, which fetches into its own, gets the seed's files.
  defp seed_deps(seed, slot, roots, scratch?) do
    if scratch? or not match?({:ok, _}, DepsCache.link(slot, Path.join(seed, "deps"))) do
      File.rm_rf!(Path.join(slot, "deps"))
      link_tree(Path.join(seed, "deps"), Path.join(slot, "deps"), roots, slot, scratch?)
    end
  end

  @doc """
  Gives the loop group read and write on each entry under `path`, search where its owner
  has it, and set-group-ID on each directory (`coding-loop/FR-10179`); links stay as they
  are and an entry another account owns is left alone.
  """
  @spec share(Path.t()) :: :ok
  def share(path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: type, mode: mode}} when type in [:regular, :directory] ->
        mode = Bitwise.band(mode, 0o7777)
        bits = Bitwise.bor(0o060, if(Bitwise.band(mode, 0o100) != 0, do: 0o010, else: 0))
        bits = if type == :directory, do: Bitwise.bor(bits, 0o2000), else: bits
        if Bitwise.band(mode, bits) != bits, do: File.chmod(path, Bitwise.bor(mode, bits))
        if type == :directory, do: Enum.each(ls(path), &share(Path.join(path, &1)))
        :ok

      _ ->
        :ok
    end
  end

  # ⚠️ A dependency the new lock dropped keeps its build, linked into the `deps/` just replaced.
  defp prune_orphans(slot, envs) do
    for %{dep: dep, kind: :dangling} <- Gatehouse.OpenSpec.Warm.check(slot),
        not File.dir?(Path.join([slot, "deps", dep])),
        env <- envs,
        do: File.rm_rf!(Path.join([slot, "_build", env, "lib", dep]))
  end

  defp copy_libs(from, into) do
    for dep <- ls(from) do
      target = Path.join(into, dep)
      File.rm_rf!(target)
      File.mkdir_p!(into)
      File.cp_r!(Path.join(from, dep), target)
      dep
    end
  end

  @doc """
  Mix's manifests in `<lib>/.mix` hold absolute paths of the checkout they
  were built in (the deps and build paths, Erlang targets): those under
  `roots` name their twins in `slot`, the file's mtime kept, so Mix finds
  the copied app built where it stands (`coding-loop/FR-1903`).
  """
  @spec relocate(Path.t(), [Path.t()], Path.t()) :: :ok
  def relocate(lib, roots, slot) do
    for file <- Path.wildcard(Path.join([lib, ".mix", "compile.*"])),
        {:ok, <<131, _::binary>> = bytes} <- [File.read(file)],
        {:ok, term} <- [decode(bytes)],
        (moved = moved_term(term, roots, slot)) != term do
      %File.Stat{mtime: mtime} = File.stat!(file, time: :posix)
      File.write!(file, :erlang.term_to_binary(moved))
      File.touch!(file, mtime)
    end

    :ok
  end

  defp decode(bytes) do
    {:ok, :erlang.binary_to_term(bytes)}
  rescue
    ArgumentError -> :error
  end

  defp moved_term("/" <> _ = path, roots, slot), do: moved(path, roots, slot)

  defp moved_term([head | tail], roots, slot),
    do: [moved_term(head, roots, slot) | moved_term(tail, roots, slot)]

  defp moved_term(tuple, roots, slot) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> moved_term(roots, slot) |> List.to_tuple()

  defp moved_term(%{} = map, roots, slot),
    do: map |> Map.to_list() |> moved_term(roots, slot) |> Map.new()

  defp moved_term(other, _roots, _slot), do: other

  defp ls(dir) do
    case File.ls(dir) do
      {:ok, names} -> names
      _ -> []
    end
  end

  defp link_tree(from, to, roots, slot, copy?) do
    case File.lstat(from) do
      {:ok, %File.Stat{type: :directory}} ->
        File.mkdir_p!(to)

        for name <- File.ls!(from),
            do: link_tree(Path.join(from, name), Path.join(to, name), roots, slot, copy?)

      {:ok, %File.Stat{type: :symlink}} ->
        {:ok, target} = :file.read_link(from)
        File.ln_s!(moved(to_string(target), roots, slot), to)

      {:ok, _} ->
        if copy? or rewritten?(from), do: File.cp!(from, to), else: link_file(from, to)
    end
  end

  # Files git and rebar3 rewrite in place in a dependency (refs, logs, `_build/`):
  # a hard link would carry the slot's write into the seed and damage it.
  defp rewritten?(path), do: path =~ ~r{/\.git/(?!objects/)|/_build/}

  @doc """
  Hard-links `from` at `to`, else copies it, replacing a file already at
  `to`: a process still running in a reused slot may have written one there,
  read only like a git pack (`coding-loop/FR-2144`).
  """
  @spec link_file(Path.t(), Path.t()) :: :ok
  def link_file(from, to) do
    with {:error, _} <- File.ln(from, to),
         _ = File.rm(to),
         {:error, _} <- File.ln(from, to),
         do: File.cp!(from, to)

    :ok
  end

  @doc "Points Mix's absolute `priv/`, `include/` and `src/` links in `<libs>/<app>` under `roots` at their twins in `slot`."
  @spec relink(Path.t(), [Path.t()], Path.t()) :: :ok
  def relink(libs, roots, slot) do
    for link <- Path.wildcard(Path.join(libs, "*/*")),
        {:ok, target} <- [:file.read_link(link)],
        target = to_string(target),
        (moved = moved(target, roots, slot)) != target do
      File.rm!(link)
      File.ln_s!(moved, link)
    end

    :ok
  end

  defp moved("/" <> _ = target, roots, slot) do
    Enum.find_value(roots, target, fn root ->
      cond do
        target == root ->
          slot

        String.starts_with?(target, root <> "/") ->
          Path.join(slot, Path.relative_to(target, root))

        true ->
          nil
      end
    end)
  end

  defp moved(target, _roots, _slot), do: target

  @doc """
  Drops the seeds under `warm` past the 3 newest, and any unused for 7 days,
  then the oldest while all seeds hold more than `bound` bytes (default 4
  times the newest seed's, `coding-loop/FR-1633`), never a key in `live`, the
  newest key, nor any when `bound` is below the newest seed's bytes; the keys
  dropped. `now` is the clock.
  """
  @spec prune(Path.t(), [String.t()], DateTime.t(), non_neg_integer() | nil) :: [String.t()]
  def prune(warm, live, now \\ DateTime.utc_now(), bound \\ nil) do
    keys =
      for name <- ls(warm),
          not String.starts_with?(name, "."),
          File.dir?(Path.join(warm, name)),
          do: {name, used(Path.join(warm, name))}

    by_use = keys |> Enum.sort_by(&elem(&1, 1), :desc) |> Enum.map(&elem(&1, 0))
    newest = Enum.take(by_use, @keep)
    cutoff = DateTime.to_unix(now) - @unused_days * 86_400
    droppable = fn key -> key not in live and not locked?(warm, key) end

    old =
      for {key, at} <- keys, key not in newest or at < cutoff, droppable.(key) do
        File.rm_rf!(dir(warm, key))
        key
      end

    old ++ over_bound(warm, by_use -- old, bound, droppable)
  end

  defp over_bound(_warm, [], _bound, _droppable), do: []

  defp over_bound(warm, [first | _] = keys, bound, droppable) do
    sizes = Map.new(keys, &{&1, bytes(dir(warm, &1))})
    bound = bound || 4 * sizes[first]

    if bound < sizes[first] do
      []
    else
      keys
      |> tl()
      |> Enum.reverse()
      |> Enum.filter(droppable)
      |> Enum.reduce_while({Enum.sum(Map.values(sizes)), []}, fn key, {total, dropped} ->
        if total > bound do
          File.rm_rf!(dir(warm, key))
          {:cont, {total - sizes[key], [key | dropped]}}
        else
          {:halt, {total, dropped}}
        end
      end)
      |> elem(1)
      |> Enum.reverse()
    end
  end

  @doc """
  After the base of `repo` moved to `commit`, builds the seed of its lock key
  under the pool's `warm` when it is not whole and no writer holds it, then
  prunes: `:present`, `:building`, `:started` or `:none` (no `mix.lock`).
  Options: `:start` (`fn fun -> any end`, default `Task.start/1`; the watch
  does not wait for the build), `:cmd` (the mix commands of the scratch
  checkout's preparation) and `:now`.
  """
  @spec refresh(Path.t(), String.t(), map(), keyword()) :: :present | :building | :started | :none
  def refresh(repo, commit, pool, opts \\ []) do
    warm = pool.warm
    key = key_of_commit(repo, commit)

    cond do
      key == nil ->
        :none

      match?({:ok, _}, seed(warm, key)) ->
        freshen(repo, commit, warm, opts)
        :present

      locked?(warm, key) ->
        :building

      true ->
        start = opts[:start] || (&Task.start/1)

        start.(fn ->
          ensure(warm, key, &from_commit(repo, commit, key, &1, opts), opts)

          prune(
            warm,
            [key | live_keys(pool)],
            opts[:now] || DateTime.utc_now(),
            pool[:warm_bytes]
          )

          DepsCache.gc(warm)
        end)

        :started
    end
  end

  # The lock key of every slot of every pool beside this one.
  defp live_keys(pool) do
    for file <- Path.wildcard(Path.join([Path.dirname(pool.dir), "*", "*.key"])),
        {:ok, key} <- [File.read(file)],
        do: String.trim(key)
  end

  # The built scratch checkout of `repo` follows the base at its lock key: checked out at
  # `commit` and prepared, so a lane takes a whole build of the current base (`lend/3`).
  defp freshen(repo, commit, warm, opts) do
    dir = scratch_dir(warm, repo)

    if File.regular?(Path.join(dir, @stamp)) and not held?(dir <> ".lock") and
         Git.run(dir, ["rev-parse", "HEAD"]) != Git.run(repo, ["rev-parse", commit]) do
      cmd = niced(opts[:cmd] || (&Lagrange.Loop.Prepared.run_mix/3))

      (opts[:start] || (&Task.start/1)).(fn ->
        holding(dir <> ".lock", opts, fn ->
          with :ok <- scratch(repo, dir, commit),
               do: Lagrange.Loop.Worktree.prepare(dir, cmd: cmd)
        end)
      end)
    end
  end

  defp scratch_dir(warm, repo), do: Path.join([warm, ".scratch", Path.basename(repo)])

  @doc """
  Runs `fun` on the built scratch checkout of `repo` under `warm`, the whole build of
  the base the watch keeps (`coding-loop/FR-446`), its lock held so no build runs in
  it meanwhile: `fun`'s result, or `false` when there is no built one or a build
  holds it.
  """
  @spec lend(Path.t(), Path.t(), (Path.t() -> term())) :: term() | false
  def lend(warm, repo, fun) do
    dir = scratch_dir(warm, repo)

    with true <- File.regular?(Path.join(dir, @stamp)),
         :ok <- take_lock(dir <> ".lock") do
      try do
        fun.(dir)
      after
        release_lock(dir <> ".lock")
      end
    else
      _ -> false
    end
  end

  @doc "Whether a live writer holds the seed of `key`."
  @spec locked?(Path.t(), String.t()) :: boolean()
  def locked?(warm, key), do: held?(dir(warm, key) <> ".lock")

  # The seed's source: a scratch checkout of `commit` at a fixed path per
  # repository, one build at a time, prepared, each package's dependencies
  # built, then copied into the seed, its cost recorded (`coding-loop/FR-1633`).
  # Its `deps/` and every `_build/` stay for the next key; `_build/SEED` names
  # the seed they match, and a scratch without it is first seeded from the
  # newest whole seed it built. With the configuring files of that seed, only
  # the dependencies Mix finds stale compile (`coding-loop/FR-446`).
  defp from_commit(repo, commit, key, seed, opts) do
    warm = Path.dirname(seed)
    scratch = scratch_dir(warm, repo)
    opts = Keyword.put(opts, :cmd, niced(opts[:cmd] || (&Lagrange.Loop.Prepared.run_mix/3)))
    File.mkdir_p!(Path.dirname(scratch))

    holding(scratch <> ".lock", opts, fn ->
      {{result, from, built, failed}, cost} =
        Lagrange.Loop.Prepared.measure(
          fn -> build_scratch(repo, scratch, commit, {warm, key, seed}, opts) end,
          Keyword.take(opts, [:clock, :cpu])
        )

      Lagrange.Loop.Prepared.record(
        repo,
        nil,
        Map.merge(cost, %{
          "source" => "seed_build",
          "key" => key,
          "from" => from,
          "packages" => built,
          "failed" => failed,
          "status" => if(result == :ok, do: "ok", else: "failed")
        })
      )

      result
    end)
  end

  defp build_scratch(repo, scratch, commit, {warm, key, seed}, opts) do
    with :ok <- scratch(repo, scratch, commit) do
      stamp = Path.join(scratch, @stamp)
      matched = File.read(stamp)
      File.rm(stamp)
      from = newest(warm, scratch, key)
      if from && matched != {:ok, from}, do: seed_slot(warm, from, scratch, scratch: true)
      configs = configs(scratch)

      task =
        if from && File.read(Path.join(dir(warm, from), @configs)) == {:ok, configs},
          do: "deps.loadpaths",
          else: "deps.compile"

      case Lagrange.Loop.Worktree.prepare(scratch, Keyword.take(opts, [:cmd])) do
        :ok ->
          deps_compile(scratch, opts[:cmd], task, @envs -- [@env], [])
          {built, failed} = build_packages(scratch, task, opts)
          for rel <- failed, do: say("warm seed #{key}: #{rel} failed mix #{task}, left out")
          result = fill(seed, scratch, key, Keyword.merge(opts, configs: configs, failed: failed))
          if result == :ok, do: File.write!(stamp, key)
          {result, from, built, failed}

        error ->
          {error, from, 0, []}
      end
    else
      error -> {error, nil, 0, []}
    end
  end

  # The newest whole seed under `warm` built from `scratch`, other than `key`.
  defp newest(warm, scratch, key) do
    for name <- ls(warm),
        name != key,
        {:ok, %{source: ^scratch}} <- [seed(warm, name)],
        {:ok, %File.Stat{mtime: at}} <- [
          File.stat(Path.join([warm, name, @complete]), time: :posix)
        ] do
      {at, name}
    end
    |> Enum.max(fn -> {0, nil} end)
    |> elem(1)
  end

  # A digest of the config files of `dir` and its packages that configure a
  # dependency their `mix.lock` locks: Mix rebuilds no dependency they change.
  defp configs(dir) do
    for rel <- ["" | packages(dir)],
        pkg = Path.join(dir, rel),
        lock = if(File.regular?(Path.join(pkg, "mix.lock")), do: pkg, else: dir),
        deps = locked(String.trim(File.read!(Path.join(lock, "mix.lock")))),
        file <- Path.wildcard(Path.join([pkg, "config", "*.exs"])),
        bytes = File.read!(file),
        configures?(bytes, deps),
        do: [rel, 0, Path.basename(file), 0, String.trim(bytes), 0]
  rescue
    File.Error -> []
  else
    parts -> :sha256 |> :crypto.hash(parts) |> Base.encode16(case: :lower)
  end

  defp say(line), do: IO.puts(:stderr, "loop: " <> line)

  # Every mix command of a seed build runs at the lowest CPU priority
  # (`coding-loop/FR-1903`), with the running toolchain's mix: a `lagrange-mix`
  # on PATH would build on a seat and leave the seed's `_build` stale.
  defp niced(run) do
    mix =
      case ServiceUnit.mix() do
        {:ok, mix} -> mix
        {:error, _} -> "mix"
      end

    fn ["mix" | args], dir, env -> run.(["nice", "-n", "19", mix | args], dir, env) end
  end

  # `mix <task>` in each package of `dir`, one at a time, in each env
  # (`coding-loop/FR-1902`), on the root's `deps/` unless the package has
  # its own (`coding-loop/FR-1600`); a package whose build fails loses that
  # env's build, so the seed leaves it out. The packages built and failed.
  defp build_packages(dir, task, opts) do
    {ok, failed} =
      dir
      |> packages()
      |> Enum.split_with(fn rel ->
        pkg = Path.join(dir, rel)

        deps =
          if File.dir?(Path.join(pkg, "deps")),
            do: [],
            else: [{"MIX_DEPS_PATH", Path.join(dir, "deps")}]

        deps_compile(pkg, opts[:cmd], task, @envs, deps) == []
      end)

    {length(ok), failed}
  end

  # The envs whose build failed.
  defp deps_compile(dir, run, task, envs, extra) do
    for env <- envs, not match?({_, 0}, run.(["mix", task], dir, [{"MIX_ENV", env} | extra])) do
      File.rm_rf!(Path.join([dir, "_build", env, "lib"]))
      env
    end
  end

  @doc "Checks `commit` of `repo` out in the detached worktree `dir`, made when missing; its `deps/` and `_build/` stay."
  @spec scratch(Path.t(), Path.t(), String.t()) :: :ok | {:error, {integer(), String.t()}}
  def scratch(repo, dir, commit) do
    steps =
      if File.exists?(Path.join(dir, ".git")) do
        Git.unlock(dir)

        [
          {dir, ["checkout", "-q", "--detach", "--force", commit]},
          {dir, ["clean", "-q", "-fdx", "-e", "deps/", "-e", "_build/"]}
        ]
      else
        File.mkdir_p!(Path.dirname(dir))

        [
          {repo, ["worktree", "prune"]},
          {repo, ["worktree", "add", "-q", "--detach", dir, commit]}
        ]
      end

    Enum.reduce_while(steps, :ok, fn {at, args}, :ok ->
      case Git.run(at, args) do
        {:ok, _} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  @doc "Marks the seed at `dir` as used now."
  @spec touch(Path.t()) :: :ok
  def touch(dir), do: File.write!(Path.join(dir, @used), "")

  defp used(dir) do
    case File.stat(Path.join(dir, @used), time: :posix) do
      {:ok, %File.Stat{mtime: at}} -> at
      _ -> 0
    end
  end

  @doc """
  Takes the lock `path` for the calling process (`coding-loop/FR-10321`): a
  `flock(1)` the kernel holds for a port this process owns, so it ends with
  the process, however that ends, and with its OS process. `:busy` while
  another holds it. The file names the holder's OS pid.
  """
  @spec take_lock(Path.t()) :: :ok | :busy
  def take_lock(path) do
    port =
      Lagrange.Loop.Spawn.open(
        flock(),
        ["-n", "-E", "75", path, "sh", "-c", "echo held; while :; do sleep 3600; done"],
        deadline: @lock_ms,
        port: [:binary, :exit_status]
      )

    receive do
      {^port, {:data, "held" <> _}} ->
        Process.put({__MODULE__, path}, port)
        File.write(path, System.pid())
        :ok

      {^port, {:exit_status, _}} ->
        :busy
    end
  end

  @doc "Releases the lock `path` the calling process took, once its holder exited."
  @spec release_lock(Path.t()) :: :ok
  def release_lock(path) do
    with port when is_port(port) <- Process.delete({__MODULE__, path}),
         do: Lagrange.Loop.Spawn.stop(port, 5_000)

    :ok
  end

  @doc "Whether a process holds the lock `path`."
  @spec held?(Path.t()) :: boolean()
  def held?(path) do
    File.exists?(path) and
      match?(
        {_, 75},
        Lagrange.Loop.Spawn.cmd(flock(), ["-n", "-E", "75", path, "true"], deadline: 10_000)
      )
  end

  defp flock, do: System.find_executable("flock") || "/usr/bin/flock"
end
