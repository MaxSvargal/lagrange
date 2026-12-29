defmodule Gatehouse.OpenSpec.Warm do
  @moduledoc """
  A worktree's warm build (`testing/FR-1326`, `testing/FR-1327`).

  `check/1` reads a worktree's `_build/*/lib/*/` links and the `priv/` of its
  native dependencies with `lstat` and directory listings only: it starts no
  `mix` and reads no file content. It names each dependency whose build link
  dangles into `deps/`, or whose native code (`c_src`, a `Makefile`, `priv/native`) has
  a `priv/` with no file in it, here or in a build, with the command that mends it.
  """

  alias Gatehouse.Handback
  alias Gatehouse.OpenSpec.{DepsCache, LaneNew}

  @type finding :: %{dep: String.t(), kind: :dangling | :no_shared_object, fix: String.t()}

  # A bound on the `priv/` walk, so a link cycle under a build's `priv/` cannot keep it going.
  @walk_depth 16

  @doc """
  The findings of `dir`'s build, `[]` when it is warm. `ls:` lists one directory (default
  `File.ls/1`); a test passes its own to count what the check lists.
  """
  @spec check(Path.t(), keyword()) :: [finding()]
  def check(dir, opts \\ []) do
    ls = Keyword.get(opts, :ls, &File.ls/1)
    dangling = dangling(dir)
    named = MapSet.new(dangling, & &1.dep)
    unbuilt = Enum.reject(unbuilt(dir, ls), &MapSet.member?(named, &1.dep))
    Enum.sort_by(dangling ++ unbuilt, &{&1.dep, &1.kind})
  end

  # ⚠️ One listing per build directory and one `readlink` per entry; only a link into
  # `deps/` costs a `stat`.
  defp dangling(dir) do
    for lib <- Path.wildcard(Path.join(dir, "_build/*/lib/*")),
        {:ok, names} <- [File.ls(lib)],
        name <- names,
        not String.starts_with?(name, "."),
        link = Path.join(lib, name),
        {:ok, target} <- [:file.read_link(link)],
        into_deps?(link, target),
        not File.exists?(link),
        uniq: true,
        do: %{
          dep: Path.basename(lib),
          kind: :dangling,
          fix: "mix gatehouse.worktree.warm #{dir} --from SIBLING"
        }
  end

  @doc """
  Points each link of `dir`'s build roots (`_build/ENV` and `_build/as-USER/ENV`) that
  resolves to nothing and names a file under a `deps/` at that file under `dir`'s own
  `deps/`, when it is there: the deps cache a run linked into may be gone
  (`coding-loop/FR-10191`). The links it repointed.
  """
  @spec relink(Path.t()) :: [Path.t()]
  def relink(dir) do
    deps = Path.join(Path.expand(dir), "deps")

    for lib <-
          Path.wildcard(Path.join(dir, "_build/*/lib/*")) ++
            Path.wildcard(Path.join(dir, "_build/as-*/*/lib/*")),
        {:ok, names} <- [File.ls(lib)],
        name <- names,
        link = Path.join(lib, name),
        {:ok, target} <- [:file.read_link(link)],
        not File.exists?(link),
        own = own_target(deps, link, to_string(target)),
        own != nil and File.exists?(own),
        tmp = link <> ".relink",
        File.rm(tmp) in [:ok, {:error, :enoent}],
        File.ln_s(own, tmp) == :ok,
        File.rename(tmp, link) == :ok,
        do: link
  end

  defp own_target(deps, link, target) do
    parts = Path.split(Path.expand(target, Path.dirname(link)))

    case parts |> Enum.reverse() |> Enum.find_index(&(&1 == "deps")) do
      after_deps when is_integer(after_deps) and after_deps > 0 ->
        Path.join([deps | Enum.take(parts, -after_deps)])

      _ ->
        nil
    end
  end

  # ⚠️ A path dependency's `priv/` that its package never made is Mix's own, no finding.
  defp into_deps?(link, target) do
    "deps" in Path.split(Path.expand(to_string(target), Path.dirname(link)))
  end

  # ⚠️ A dependency with a port executable in `priv/` is built.
  defp unbuilt(dir, ls) do
    for dep_dir <- Path.wildcard(Path.join(dir, "deps/*")),
        dep = Path.basename(dep_dir),
        native?(dep_dir),
        File.dir?(Path.join(dep_dir, "priv")),
        not built?(dir, dep_dir, dep, ls),
        uniq: true,
        do: %{dep: dep, kind: :no_shared_object, fix: "mix deps.compile #{dep} --force"}
  end

  defp native?(dep_dir) do
    case File.ls(dep_dir) do
      {:ok, names} ->
        Enum.any?(~w(c_src Makefile), &(&1 in names and File.exists?(Path.join(dep_dir, &1)))) or
          ("priv" in names and File.exists?(Path.join(dep_dir, "priv/native")))

      {:error, _} ->
        false
    end
  end

  # ⚠️ Each `priv/` is walked depth first until its first regular file: a built dependency
  # costs a listing or two, not a walk of every file it ships.
  defp built?(dir, dep_dir, dep, ls) do
    [Path.join(dep_dir, "priv") | Path.wildcard(Path.join(dir, "_build/*/lib/#{dep}/priv"))]
    |> Enum.any?(&any_file?(&1, ls, @walk_depth))
  end

  defp any_file?(_path, _ls, 0), do: false

  defp any_file?(path, ls, depth) do
    case ls.(path) do
      {:ok, names} ->
        # ⚠️ A dot file (a `.gitkeep`) is no artifact, as `Path.wildcard/1` never matched one.
        paths = for name <- names, not String.starts_with?(name, "."), do: Path.join(path, name)

        Enum.any?(paths, &File.regular?/1) or
          paths |> Enum.filter(&File.dir?/1) |> Enum.any?(&any_file?(&1, ls, depth - 1))

      {:error, _} ->
        false
    end
  end

  @doc """
  Warms the worktree `dir` (`testing/FR-1326`) from the sibling `from:` (default the repository's main
  checkout) when its `mix.lock` equals `dir`'s: the sibling's `deps/` and `_build/` are copied in, the
  links repaired as `testing/FR-1175` does, and the once-per-lock stamp written. Returns what it did.
  Before the copy, a sibling's test build that Mix would compile again (`outdated/1`) is brought
  current there once (`testing/FR-9177`).
  `dir` must be a worktree, and the sibling must hold a `_build/`; nothing is changed otherwise.
  `as:` is that of `Gatehouse.OpenSpec.LaneNew.clone_in/3`, `mix:` names the `mix` executable, `env:` adds to the env of its runs and `hang_ms:` bounds a
  run that prints nothing and uses no CPU (`Gatehouse.Child`).
  """
  @spec warm(Path.t(), keyword()) :: {:ok, map()} | {:error, String.t()}
  def warm(dir, opts \\ []) do
    dir = Path.expand(dir)

    with :ok <- worktree(dir),
         {:ok, from} <- source(dir, opts[:from]) do
      cond do
        read_lock(from) != read_lock(dir) ->
          cold(from, dir, opts)

        warm?(dir) ->
          {:ok, %{copied: false, compiled: []}}

        true ->
          current(from, opts)
          with {:ok, done} <- copy_from(from, dir, opts[:as]), do: build_gaps(dir, done, opts)
      end
    end
  end

  @doc """
  The apps of `dir`'s test build that Mix compiles again on its next run: each whose `.mix/`
  holds no `compile.elixir_scm`, as `Gatehouse.StaleDependents` leaves a stale dependent.
  """
  @spec outdated(Path.t()) :: [String.t()]
  def outdated(dir) do
    for manifests <- Path.wildcard(Path.join(dir, "_build/test/lib/*/.mix"), match_dot: true),
        not File.regular?(Path.join(manifests, "compile.elixir_scm")),
        do: manifests |> Path.dirname() |> Path.basename()
  end

  # testing/FR-9177: lanes started at once copy one current build instead of each compiling every
  # dependency the sibling's build left stale. Mix's build lock of the sibling lets one run compile
  # while the others wait, then find nothing to do. A run that waits on a holder that does not move
  # ends at the hang bound; the lane is then seeded as it is, and a note names the holder.
  defp current(from, opts) do
    with [_ | _] <- outdated(from),
         mix when is_binary(mix) <- opts[:mix] || System.find_executable("mix"),
         {out, status} when status != 0 <-
           Gatehouse.Child.cmd(mix, ["deps.loadpaths"],
             cd: from,
             env: mix_env() ++ (opts[:env] || []),
             hang_ms: opts[:hang_ms],
             root: from,
             label: "mix deps.loadpaths"
           ) do
      holder =
        case ~r/held by process (\d+)/ |> Regex.scan(out) |> List.last() do
          [_, pid] -> "Mix's build lock there is held by process #{pid}; "
          nil -> ""
        end

      IO.puts(
        :stderr,
        "gatehouse.lane.new: the test build of #{from} was not brought current " <>
          "(mix deps.loadpaths exited #{status}); #{holder}the lane compiles what is stale itself:\n" <>
          tail(out)
      )
    end

    :ok
  end

  defp worktree(dir) do
    case System.cmd("git", ["rev-parse", "--show-toplevel"], cd: dir, stderr_to_stdout: true) do
      {top, 0} ->
        if physical(String.trim(top)) == physical(dir), do: :ok, else: not_a_worktree(dir)

      _ ->
        not_a_worktree(dir)
    end
  rescue
    _ -> not_a_worktree(dir)
  end

  defp not_a_worktree(dir), do: {:error, "#{dir} is not a worktree of a repository"}

  defp source(dir, nil) do
    with {out, 0} <-
           System.cmd("git", ["rev-parse", "--git-common-dir"], cd: dir, stderr_to_stdout: true),
         main = Path.dirname(Path.expand(String.trim(out), dir)),
         true <- physical(main) != physical(dir) do
      source(dir, main)
    else
      _ -> {:error, "#{dir} has no sibling worktree to warm from; pass --from"}
    end
  end

  defp source(dir, from) do
    from = Path.expand(from)

    cond do
      physical(from) == physical(dir) ->
        {:error, "the sibling #{from} is the worktree itself"}

      not File.dir?(Path.join(from, "_build")) ->
        {:error, "the sibling #{from} has no _build/ to copy"}

      true ->
        {:ok, from}
    end
  end

  defp warm?(dir) do
    prepared?(dir) and File.dir?(Path.join(dir, "deps")) and check(dir) == []
  end

  # A different lock copies no build; the worktree fetches and compiles as a cold
  # preparation does.
  defp cold(from, dir, opts) do
    IO.puts(:stderr, "mix.lock differs between #{from} and #{dir}; preparing #{dir} cold")
    mix = opts[:mix] || System.find_executable("mix")

    steps =
      if match?({:ok, _}, DepsCache.link(dir, :existing)),
        do: ~w(compile),
        else: ~w(deps.get compile)

    if steps != ~w(compile), do: DepsCache.own(dir)

    Enum.reduce_while(steps, :ok, fn step, :ok ->
      case System.cmd(mix, [step],
             cd: dir,
             env: mix_env() ++ (opts[:env] || []),
             stderr_to_stdout: true
           ) do
        {_, 0} -> {:cont, :ok}
        {out, _} -> {:halt, {:error, "mix #{step} failed in #{dir}:\n" <> tail(out)}}
      end
    end)
    |> case do
      :ok ->
        DepsCache.link(dir)
        File.mkdir_p!(Path.join(dir, "_build"))
        File.write!(Path.join(dir, "_build/gatehouse_prepared"), stamp(dir))
        still_missing(dir, %{copied: false, compiled: []})

      error ->
        error
    end
  end

  defp read_lock(dir), do: File.read(Path.join(dir, "mix.lock"))

  defp copy_from(from, dir, as) do
    LaneNew.clone_in(from, dir, as)
    Handback.relink(Path.join(from, "_build"), Path.join(dir, "_build"))
    File.write!(Path.join(dir, "_build/gatehouse_prepared"), stamp(dir))
    {:ok, %{copied: true, compiled: []}}
  end

  # Only a dependency the check names is built; one the copy brought whole is not touched.
  defp build_gaps(dir, done, opts) do
    case Enum.uniq(for finding <- check(dir), do: finding.dep) do
      [] -> {:ok, done}
      deps -> compile(dir, deps, done, opts)
    end
  end

  defp compile(dir, deps, done, opts) do
    mix = opts[:mix] || System.find_executable("mix")

    DepsCache.own(dir)
    for dep <- deps, do: File.rm_rf!(Path.join([dir, "_build/test/lib", dep]))

    Enum.reduce_while(deps, :ok, fn dep, :ok ->
      case System.cmd(mix, ["deps.compile", dep, "--force"],
             cd: dir,
             env: mix_env() ++ (opts[:env] || []),
             stderr_to_stdout: true
           ) do
        {_, 0} -> {:cont, :ok}
        {out, _} -> {:halt, {:error, "mix deps.compile #{dep} failed in #{dir}:\n" <> tail(out)}}
      end
    end)
    |> case do
      :ok -> still_missing(dir, %{done | compiled: deps})
      error -> error
    end
  end

  defp still_missing(dir, done) do
    case check(dir) do
      [] ->
        {:ok, done}

      findings ->
        {:error,
         "#{dir} still lacks a dependency artifact:\n" <> Enum.join(describe(findings), "\n")}
    end
  end

  defp mix_env,
    do:
      [{"MIX_ENV", "test"}] ++
        Enum.map(~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS), &{&1, nil})

  defp tail(out), do: out |> String.split("\n") |> Enum.take(-20) |> Enum.join("\n")

  # testing/FR-1069: `<lock hash> <env> <step>,...`; a copied or cold-built
  # worktree has passed deps.get and compile.
  defp stamp(dir), do: key(dir) <> " deps.get,compile\n"

  # A one-line stamp for this lock naming deps.get and compile; a stamp with
  # deps or build path lines was prepared for another deps/.
  defp prepared?(dir) do
    key = key(dir)

    with {:ok, text} <- File.read(Path.join(dir, "_build/gatehouse_prepared")),
         [line] <- String.split(text, "\n", trim: true),
         ^key <> " " <> steps <- line do
      ~w(deps.get compile) -- String.split(steps, ",") == []
    else
      _ -> false
    end
  end

  defp key(dir) do
    lock = Path.join(dir, "mix.lock") |> File.read() |> elem(1)
    Base.encode16(:crypto.hash(:sha256, lock), case: :lower) <> " test"
  end

  @doc false
  @spec physical(Path.t()) :: Path.t()
  def physical(dir) do
    case System.cmd("pwd", ["-P"], cd: dir) do
      {out, 0} -> String.trim(out)
      _ -> dir
    end
  end

  @doc "The findings as the lines a refusal prints."
  @spec describe([finding()]) :: [String.t()]
  def describe(findings) do
    for %{dep: dep, kind: kind, fix: fix} <- findings do
      what =
        if kind == :dangling,
          do: "a _build link of #{dep} points at a file that is missing",
          else: "#{dep} has native code and no built shared object in priv/"

      "#{what}; run: #{fix}"
    end
  end
end
