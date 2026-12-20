defmodule Gatehouse.OpenSpec.DepsCache do
  @moduledoc """
  One read-only `deps/` per `mix.lock` and one set of dependency builds per
  (lock, env, account, Elixir, OTP), shared by every worktree
  (`testing/FR-1109`). A cache is made once, under a `flock(1)` of
  `<cache>.lock`, into a scratch directory renamed into place; a worktree's
  `deps/` is a link to the cache of its lock, and the files of its
  `_build/ENV/lib/<dep>` are hard links into the build cache but `.mix/`,
  copied. A worktree that writes its `deps/` first owns a copy (`own/1`).
  `gc/0` drops the caches no worktree links to.
  """

  alias Gatehouse.Config

  @doc "The cache root: `GATEHOUSE_DEPS_CACHE`, default `~/.cache/lagrange/deps`."
  @spec root() :: Path.t()
  def root, do: Path.expand(Config.env("GATEHOUSE_DEPS_CACHE") || "~/.cache/lagrange/deps")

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

  @doc "Whether `dir/deps` links to a cache directory of `dir`'s own lock."
  @spec linked?(Path.t()) :: boolean()
  def linked?(dir) do
    key = key(dir)

    with true <- key != nil,
         {:ok, target} <- :file.read_link(Path.join(dir, "deps")),
         name = Path.basename(to_string(target)),
         true <- name == key or String.ends_with?(name, "-" <> key) do
      File.dir?(Path.join(dir, "deps"))
    else
      _ -> false
    end
  end

  @doc """
  Makes `dir/deps` a link to the cache of `dir`'s lock: `{:ok, cache}`. An absent
  cache is made from `from`, a `deps/` the caller holds for the same lock, else by
  moving `dir/deps` itself when it is a directory (its fetch for this lock done);
  `:existing` links only to a cache already made. `:absent` when there is no cache
  and no source, or `dir` holds no `mix.lock`.
  """
  @spec link(Path.t(), Path.t() | :existing | nil) :: {:ok, Path.t()} | :absent
  def link(dir, from \\ nil) do
    deps = Path.join(dir, "deps")

    with key when key != nil <- key(dir),
         cache = Path.join(root(), key),
         {:ok, cache} <- made(cache, from || own_dir(deps), dir) do
      unless linked?(dir), do: replace(deps, cache)
      register(cache, dir)
      {:ok, cache}
    else
      _ -> :absent
    end
  end

  defp own_dir(deps) do
    case File.lstat(deps) do
      {:ok, %File.Stat{type: :directory}} -> {:move, deps}
      _ -> nil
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
  defp locked_only?(dir, source) do
    deps = with {:move, path} <- source, do: path

    locked =
      ~r/^\s*"([^"]+)":/m
      |> Regex.scan(File.read!(Path.join(dir, "mix.lock")))
      |> Enum.map(&List.last/1)

    case File.ls(deps) do
      {:ok, names} -> Enum.all?(names, &(String.starts_with?(&1, ".") or &1 in locked))
      {:error, _} -> false
    end
  end

  # One writer per cache: the copy (or the move of a worktree's own `deps/`) goes to a
  # scratch directory under the lock, is made read-only and renamed into place.
  @make ~S"""
  [ -d "$2" ] && exit 0
  t="$2.tmp.$$"
  rm -rf "$t"
  if [ "$3" = move ]; then mv "$1" "$t"; else cp -pRH "$1" "$t"; fi || exit 1
  chmod -R a-w "$t" && mv "$t" "$2"
  """

  defp make(cache, source) do
    {mode, from} = if match?({:move, _}, source), do: source, else: {:copy, source}
    File.mkdir_p!(Path.dirname(cache))

    case locked(cache, @make, [from, cache, to_string(mode)]) do
      {_, 0} -> {:ok, cache}
      {out, _} -> note("#{cache} was not made: " <> String.trim(out))
    end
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

  # The link, or the writable copy, takes `deps`'s place by rename.
  defp replace(deps, with) do
    id = "#{System.pid()}-#{System.unique_integer([:positive])}"
    new = "#{deps}.new-#{id}"
    old = "#{deps}.old-#{id}"

    :ok =
      case with do
        {:copy, from} -> copy(from, new)
        cache -> File.ln_s(cache, new)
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

  defp copy(from, to) do
    with {_, 0} <- Gatehouse.Clone.copy(from, to, flags: ["-H"]),
         {_, 0} <- System.cmd("chmod", ["-R", "u+w", to], stderr_to_stdout: true) do
      :ok
    else
      {out, _} -> raise File.Error, reason: String.trim(out), action: "copy", path: from
    end
  end

  # `<cache>.users/<hash of dir>` links to `dir/deps`; `gc/0` reads it.
  defp register(cache, dir) do
    users = cache <> ".users"
    deps = Path.join(Path.expand(dir), "deps")
    entry = Path.join(users, :sha256 |> :crypto.hash(deps) |> Base.encode16(case: :lower))
    File.mkdir_p!(users)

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
      if File.dir?(deps), do: replace(deps, {:copy, deps}), else: File.rm(deps)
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
  `from` when absent. The apps given; a name `from` lacks is skipped.
  """
  @spec link_libs(Path.t(), Path.t(), [String.t()], String.t(), String.t()) :: [String.t()]
  def link_libs(from, to, names, key, env) do
    names = Enum.filter(names, &File.dir?(Path.join(from, &1)))
    account = Config.env("USER") || "user"
    otp = to_string(:erlang.system_info(:otp_release))

    cache =
      Path.join([root(), "build", Enum.join([key, env, account, System.version(), otp], "-")])

    File.mkdir_p!(Path.dirname(cache))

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
    [ -L "$e" ] && [ "$(readlink "$(readlink "$e")" 2>/dev/null)" = "$1" ] && exit 3
  done
  chmod -R u+w "$1" 2>/dev/null
  rm -rf "$1" "$1.users"
  for b in "$3/build/$2"-*; do [ -e "$b" ] && chmod -R u+w "$b" && rm -rf "$b"; done
  exit 0
  """

  @doc """
  Drops each cache whose registered worktrees no longer link to it, with its build
  caches, and the registrations that went stale. The caches dropped.
  """
  @spec gc() :: [Path.t()]
  def gc do
    root = root()

    for users <- Path.wildcard(Path.join(root, "*.users")),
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
             {:ok, target} <- :file.read_link(to_string(deps)),
             true <- to_string(target) == cache do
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
