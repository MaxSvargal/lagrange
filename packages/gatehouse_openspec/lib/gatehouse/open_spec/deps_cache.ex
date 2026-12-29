defmodule Gatehouse.OpenSpec.DepsCache do
  @moduledoc """
  One read-only `deps/` per `mix.lock` and one set of dependency builds per
  (lock, env, account, Elixir, OTP), shared by every worktree
  (`testing/FR-1109`). The caches live under `GATEHOUSE_DEPS_CACHE`, else the
  `deps-cache` beside the loop's `_loop` directory the worktree sits in,
  group-shared; a worktree outside one shares nothing. A cache is made once,
  under a `flock(1)` of `<cache>.lock`, into a scratch directory renamed into
  place. A worktree's `deps/` is its own writable copy of the cache
  (copy-on-write where the disk allows), so its path dependencies resolve
  inside the worktree; `.gatehouse_deps_cache` in it names the lock it was
  copied for. The files of its `_build/ENV/lib/<dep>` are hard links into the
  build cache but `.mix/`, copied. `gc/1` drops the caches no worktree holds.
  """

  alias Gatehouse.Config

  @marker ".gatehouse_deps_cache"

  @doc """
  The cache root for `dir`: `GATEHOUSE_DEPS_CACHE`, else `<_loop>/deps-cache` of
  the nearest ancestor of `dir` named `_loop`, else nil.
  """
  @spec root(Path.t()) :: Path.t() | nil
  def root(dir) do
    case Config.env("GATEHOUSE_DEPS_CACHE") do
      path when path in [nil, ""] -> loop_cache(Path.expand(dir))
      path -> Path.expand(path)
    end
  end

  defp loop_cache(dir) do
    cond do
      Path.basename(dir) == "_loop" -> Path.join(dir, "deps-cache")
      Path.dirname(dir) == dir -> nil
      true -> loop_cache(Path.dirname(dir))
    end
  end

  @doc "The first 16 hex digits of the sha256 of `dir/mix.lock`, nil without one."
  @spec key(Path.t()) :: String.t() | nil
  def key(dir) do
    case File.read(Path.join(dir, "mix.lock")) do
      {:ok, lock} ->
        :sha256 |> :crypto.hash(lock) |> Base.encode16(case: :lower) |> binary_part(0, 16)

      {:error, _} ->
        nil
    end
  end

  @doc "Whether `dir/deps` is a directory of its own copied from the cache of `dir`'s lock."
  @spec cached?(Path.t()) :: boolean()
  def cached?(dir) do
    deps = Path.join(dir, "deps")
    key = key(dir)

    key != nil and match?({:ok, %File.Stat{type: :directory}}, File.lstat(deps)) and
      File.read(Path.join(deps, @marker)) == {:ok, key}
  end

  @doc """
  Makes `dir/deps` a writable copy of the cache of `dir`'s lock: `{:ok, cache}`. An
  absent cache is made from `from`, a `deps/` the caller holds for the same lock,
  else from `dir/deps` itself when it is a directory (its fetch for this lock done),
  which then stays as it is; `:existing` takes only a cache already made. `:absent`
  when there is no cache root, no cache and no source, or `dir` holds no `mix.lock`.
  """
  @spec link(Path.t(), Path.t() | :existing | nil) :: {:ok, Path.t()} | :absent
  def link(dir, from \\ nil) do
    deps = Path.join(dir, "deps")
    own = match?({:ok, %File.Stat{type: :directory}}, File.lstat(deps))

    with key when key != nil <- key(dir),
         root when root != nil <- root(dir),
         cache = Path.join(root, key),
         {:ok, cache} <- made(cache, from || (own and deps) || nil, dir) do
      cond do
        cached?(dir) -> :ok
        own and from == nil -> :ok
        true -> replace(deps, cache)
      end

      File.write!(Path.join(deps, @marker), key)
      register(cache, dir)
      {:ok, cache}
    else
      _ -> :absent
    end
  end

  defp made(cache, source, dir) do
    cond do
      File.dir?(cache) -> {:ok, cache}
      source in [nil, :existing] -> :absent
      locked_only?(dir, source) -> make(cache, source)
      true -> :absent
    end
  end

  # Only a `deps/` that holds nothing but what `mix.lock` locks is a function of the lock.
  defp locked_only?(dir, deps) do
    locked =
      ~r/^\s*"([^"]+)":/m
      |> Regex.scan(File.read!(Path.join(dir, "mix.lock")))
      |> Enum.map(&List.last/1)

    case File.ls(deps) do
      {:ok, names} -> Enum.all?(names, &(String.starts_with?(&1, ".") or &1 in locked))
      {:error, _} -> false
    end
  end

  # One writer per cache: the copy goes to a scratch directory under the lock, is made
  # read-only and readable by every account, and is renamed into place.
  @make ~S"""
  [ -d "$2" ] && exit 0
  t="$2.tmp.$$"
  rm -rf "$t"
  cp -pRH "$1" "$t" || exit 1
  rm -f "$t/.gatehouse_deps_cache"
  chmod -R a-w,a+rX "$t" && mv "$t" "$2" 2>/dev/null && exit 0
  chmod -R u+w "$t"
  rm -rf "$t"
  [ -d "$2" ]
  """

  defp make(cache, source) do
    shared_dir!(Path.dirname(cache))

    case locked(cache, @make, [source, cache]) do
      {_, 0} -> {:ok, cache}
      {out, _} -> note("#{cache} was not made: " <> String.trim(out))
    end
  end

  # The cache root and its registrations are written by every account of the pool group.
  defp shared_dir!(dir) do
    File.mkdir_p!(dir)

    with {:ok, %File.Stat{mode: mode}} <- File.stat(dir),
         do: File.chmod(dir, Bitwise.bor(mode, 0o2070))
  end

  defp locked(cache, script, args) do
    case System.find_executable("flock") do
      nil ->
        System.cmd("sh", ["-c", script, "sh" | args], stderr_to_stdout: true)

      flock ->
        System.cmd(flock, [cache <> ".lock", "sh", "-c", script, "sh" | args],
          stderr_to_stdout: true
        )
    end
  end

  defp note(line) do
    IO.puts(:stderr, "gatehouse: " <> line)
    :absent
  end

  # The writable copy takes `deps`'s place by rename, in the group of the directory
  # holding it, so every account of a set-group-ID slot may write it.
  defp replace(deps, from) do
    id = "#{System.pid()}-#{System.unique_integer([:positive])}"
    new = "#{deps}.new-#{id}"
    old = "#{deps}.old-#{id}"

    with {_, 0} <- Gatehouse.Clone.copy(from, new, flags: ["-H"]),
         {_, 0} <- System.cmd("chmod", ["-R", "u+w,g+w", new], stderr_to_stdout: true) do
      System.cmd("chgrp", ["-R", to_string(File.stat!(Path.dirname(deps)).gid), new],
        stderr_to_stdout: true
      )
    else
      {out, _} -> raise File.Error, reason: String.trim(out), action: "copy", path: from
    end

    case File.lstat(deps) do
      {:ok, %File.Stat{type: :directory}} -> File.rename!(deps, old)
      {:ok, _} -> File.rm!(deps)
      _ -> :ok
    end

    File.rename!(new, deps)
    File.rm_rf(old)
    :ok
  end

  # `<cache>.users/<hash of dir>` links to `dir/deps`; `gc/1` reads it.
  defp register(cache, dir) do
    users = cache <> ".users"
    deps = Path.join(Path.expand(dir), "deps")
    entry = Path.join(users, :sha256 |> :crypto.hash(deps) |> Base.encode16(case: :lower))
    shared_dir!(users)

    unless match?({:ok, _}, :file.read_link(entry)) do
      File.rm(entry)
      File.ln_s(deps, entry)
    end

    :ok
  end

  @doc """
  Makes `dir/deps` a writable directory of `dir`'s own before anything writes it: a
  link is replaced by a copy of what it resolves to, or removed when that is gone.
  The cache is never written.
  """
  @spec own(Path.t()) :: :ok
  def own(dir) do
    deps = Path.join(dir, "deps")

    with {:ok, _} <- :file.read_link(deps) do
      if File.dir?(deps), do: replace(deps, deps), else: File.rm(deps)
    end

    :ok
  end

  @libs ~S"""
  [ -d "$2" ] && exit 0
  from=$1 cache=$2
  shift 2
  t="$cache.tmp.$$"
  rm -rf "$t" && mkdir -p "$t" || exit 1
  for name; do cp -pR "$from/$name" "$t/" || exit 1; done
  find "$t" -type f ! -path '*/.mix/*' -exec chmod a-w {} + && mv "$t" "$cache"
  """

  @doc """
  Gives `to` (a `_build/ENV/lib`) the dependency apps `names` of `from`: the files of
  each from the build cache of (`key`, `env`, this account, Elixir, OTP) as hard
  links, made read-only, `.mix/` copied and links kept; the cache is made from
  `from` when absent. The apps given; a name `from` lacks is skipped, and none
  without a cache root.
  """
  @spec link_libs(Path.t(), Path.t(), [String.t()], String.t(), String.t()) :: [String.t()]
  def link_libs(from, to, names, key, env) do
    case root(to) do
      nil -> []
      root -> link_libs(from, to, names, key, env, root)
    end
  end

  defp link_libs(from, to, names, key, env, root) do
    names = Enum.filter(names, &File.dir?(Path.join(from, &1)))
    account = Config.env("USER") || "user"
    otp = to_string(:erlang.system_info(:otp_release))

    cache =
      Path.join([root, "build", Enum.join([key, env, account, System.version(), otp], "-")])

    shared_dir!(root)
    shared_dir!(Path.dirname(cache))

    if names != [] and not File.dir?(cache) do
      locked(cache, @libs, [from, cache | names])
    end

    for name <- names, File.dir?(Path.join(cache, name)) do
      target = Path.join(to, name)
      File.rm_rf!(target)
      tree(Path.join(cache, name), target, false)
      name
    end
  end

  defp tree(from, to, manifest?) do
    case File.lstat(from) do
      {:ok, %File.Stat{type: :directory}} ->
        File.mkdir_p!(to)

        for name <- File.ls!(from),
            do: tree(Path.join(from, name), Path.join(to, name), manifest? or name == ".mix")

      {:ok, %File.Stat{type: :symlink}} ->
        {:ok, target} = :file.read_link(from)
        File.ln_s!(target, to)

      {:ok, _} when manifest? ->
        File.cp!(from, to)

      {:ok, _} ->
        with {:error, _} <- File.ln(from, to), do: File.cp!(from, to)
    end
  end

  @drop ~S"""
  for e in "$1.users"/*; do
    [ -L "$e" ] && [ "$(cat "$(readlink "$e")/.gatehouse_deps_cache" 2>/dev/null)" = "$2" ] && exit 3
  done
  chmod -R u+w "$1" 2>/dev/null
  rm -rf "$1" "$1.users"
  for b in "$3/build/$2"-*; do [ -e "$b" ] && chmod -R u+w "$b" && rm -rf "$b"; done
  exit 0
  """

  @doc """
  Drops each cache under the root of `dir` whose registered worktrees no longer hold
  a copy of it, with its build caches, and the registrations that went stale. The
  caches dropped.
  """
  @spec gc(Path.t()) :: [Path.t()]
  def gc(dir) do
    for root <- List.wrap(root(dir)),
        users <- Path.wildcard(Path.join(root, "*.users")),
        cache = String.replace_suffix(users, ".users", ""),
        not live?(users, cache),
        {_, 0} <- [locked(cache, @drop, [cache, Path.basename(cache), root])] do
      cache
    end
  end

  defp live?(users, cache) do
    entries =
      for name <- File.ls!(users), entry = Path.join(users, name) do
        with {:ok, deps} <- :file.read_link(entry),
             {:ok, key} <- File.read(Path.join(to_string(deps), @marker)),
             true <- key == Path.basename(cache) do
          true
        else
          _ ->
            File.rm(entry)
            false
        end
      end

    Enum.any?(entries)
  end
end
