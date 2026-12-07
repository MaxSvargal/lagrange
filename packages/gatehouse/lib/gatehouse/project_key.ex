defmodule Gatehouse.ProjectKey do
  @moduledoc """
  The input hash of one Mix project for a static step that judges projects
  one by one, and the pass recorded under it (`testing/FR-1125`).

  A project's hash reads the tree being judged, as `Gatehouse.StepKey` does:
  one `git ls-tree` gives each path's blob id, so the hash is the same in
  every worktree that holds the same files. It holds the step's name, its
  `salt:` (the code and tool version that judge), the files of its `globs:`
  (repository files every project reads, by content), and the project's
  own files outside `test/`, `deps/` and `_build/`.

  With `deps: :runtime` it also holds each in-repo path dependency the
  project compiles against, with its own dependencies: every file of such a
  dependency outside its `test/`, `deps/` and `_build/`. A dependency
  declared `only:` `:dev` or `:test`, whatever its `runtime:`, enters only
  through the files the project's `mix.exs` names from it and the files of
  its `lib` that define a module the project's `lib` names. `dep_filter:`, a
  predicate on a path relative to the root, keeps only the dependency files
  it accepts.
  `deps: :none` reads no dependency.

  A project whose `mix.exs` cannot be read, declares a dependency path that
  is not a literal string, lies outside the repository or is an umbrella
  has no hash, so it runs. With no tree (no git repository) and under
  `GATEHOUSE_ALL` (`mix prepush --all`, `Gatehouse.Gates.main/3`) no project
  has a hash.
  """
  @moduledoc tier: :internal

  alias Gatehouse.StepKey

  @all_env "GATEHOUSE_ALL"
  @unhashed ~w(test deps _build)
  @dev_envs [:dev, :test]

  @typedoc "`deps:` `:runtime` or `:none`, `dep_filter:`, `globs:`, `salt:` (strings), `tree:` (default the working tree)."
  @type opts :: keyword()

  @doc """
  Whether this run ignores every recorded project pass (`mix prepush --all`):
  `GATEHOUSE_ALL`, read through the `:env` override of `Gatehouse.Config.env/1`
  first, so a test sets it without writing the OS environment.
  """
  @spec all?() :: boolean()
  def all?, do: Gatehouse.Config.env(@all_env) not in [nil, "", "0"]

  @doc """
  Runs `fun`, with this VM's runs and their children marked whole when `all`
  is true, so no project is skipped on its hash; the earlier
  `GATEHOUSE_ALL` is back after it. A caller whose `:env` override names
  `GATEHOUSE_ALL` keeps its own value and the OS environment untouched.
  """
  @spec run_all(boolean() | nil, (-> result)) :: result when result: term()
  def run_all(all, fun) when all in [nil, false], do: fun.()

  def run_all(_all, fun) do
    if Map.has_key?(Gatehouse.Config.override(:env) || %{}, @all_env),
      do: fun.(),
      else: os_all(fun)
  end

  defp os_all(fun) do
    previous = Gatehouse.Config.env(@all_env)
    System.put_env(@all_env, "1")

    try do
      fun.()
    after
      if previous, do: System.put_env(@all_env, previous), else: System.delete_env(@all_env)
    end
  end

  @doc """
  `%{project => key}` for each project of `projects` (paths relative to
  `root`) that has a hash for `step`; a project missing from the map runs.
  """
  @spec keys(Path.t(), String.t(), [Path.t()], opts()) :: %{Path.t() => String.t()}
  def keys(root, step, projects, opts \\ []) do
    tree = if projects != [] and not all?(), do: tree(root, opts)

    with tree when is_binary(tree) <- tree,
         {:ok, entries} <- StepKey.entries(root, tree) do
      blobs = Map.new(entries)
      files = Enum.map(entries, &elem(&1, 0))
      globs = Gatehouse.Glob.to_regex(Keyword.get(opts, :globs, []))
      shared = for file <- files, Regex.match?(globs, file), do: [file, blobs[file]]
      salt = [step, System.version(), System.otp_release() | Keyword.get(opts, :salt, [])]
      cache = :ets.new(__MODULE__, [:set, :private])
      reader = reader(root, blobs, cache)

      try do
        for project <- projects,
            {:ok, inputs} <- [inputs(project, files, blobs, reader, opts)],
            into: %{},
            do: {project, hash(salt ++ List.flatten(shared) ++ inputs)}
      after
        :ets.delete(cache)
      end
    else
      _ -> %{}
    end
  end

  @doc """
  Splits `projects` into those to run and those whose key holds a pass in
  `store` (default `Gatehouse.StepKey.store/1`), printing each skipped one.
  Returns `{run, keys}`; record the keys of the projects that passed with
  `record/3`.
  """
  @spec split(Path.t(), String.t(), [Path.t()], opts()) :: {[Path.t()], %{Path.t() => String.t()}}
  def split(root, step, projects, opts \\ []) do
    keys = keys(root, step, projects, opts)
    store = if keys != %{}, do: Keyword.get_lazy(opts, :store, fn -> StepKey.store(root) end)

    {skipped, run} =
      Enum.split_with(projects, &(StepKey.recorded(store, keys[&1]) != :none))

    for project <- skipped,
        do:
          Mix.shell().info(
            "#{step}: #{project} passed on its hash #{String.slice(keys[project], 0, 12)}"
          )

    {run, Map.take(keys, run)}
  end

  @doc "Records a pass of each project of `passed` that has a key in `keys`."
  @spec record(Path.t(), [Path.t()], %{Path.t() => String.t()}, opts()) :: :ok
  def record(root, passed, keys, opts \\ []) do
    keyed = for project <- passed, key = keys[project], do: key

    if keyed != [] do
      store = Keyword.get_lazy(opts, :store, fn -> StepKey.store(root) end)
      Enum.each(keyed, &StepKey.record(store, &1, nil))
    end

    :ok
  end

  @doc """
  `{:ok, dirs}`: every in-repo path dependency of `project` (relative to
  `root`), runtime or dev-only, with their own, sorted, read from the
  working tree without evaluating a `mix.exs`; `:error` when one cannot be
  read, as for a project with no hash (`Gatehouse.Tests.BuildRegistry`).
  """
  @spec path_deps(Path.t(), Path.t()) :: {:ok, [Path.t()]} | :error
  def path_deps(root, project) do
    has? = &File.regular?(Path.join(root, &1))

    reader = fn path ->
      with {:error, _reason} <- File.read(Path.join(root, path)), do: :error
    end

    project = normal(project)

    with {:ok, seen} <- closure([project], MapSet.new([project]), has?, reader),
         do: {:ok, seen |> MapSet.delete(project) |> Enum.sort()}
  end

  defp closure([], seen, _has?, _reader), do: {:ok, seen}

  defp closure([project | rest], seen, has?, reader) do
    with {:ok, deps} <- deps(project, has?, reader) do
      new = for {dir, _kind} <- deps, not MapSet.member?(seen, dir), uniq: true, do: dir
      closure(rest ++ new, MapSet.union(seen, MapSet.new(new)), has?, reader)
    end
  end

  defp tree(root, opts) do
    case Keyword.fetch(opts, :tree) do
      {:ok, tree} -> tree
      :error -> if top_level?(root), do: Gatehouse.Gates.tree_hash(root)
    end
  end

  # ⚠️ Only a checkout's own root lists its paths from `root`; a folder inside another
  # checkout, or no checkout, has no tree to key on.
  defp top_level?(root) do
    match?(
      {"\n", 0},
      System.cmd("git", ["rev-parse", "--show-prefix"], cd: root, stderr_to_stdout: true)
    )
  end

  defp inputs(project, files, blobs, reader, opts) do
    own = own_files(project, files)

    case Keyword.get(opts, :deps, :none) do
      :none ->
        {:ok, ["project", project | pairs(own, blobs)]}

      :runtime ->
        with {:ok, dep_files} <- dep_files(project, files, blobs, reader) do
          dep_files = Enum.filter(dep_files, Keyword.get(opts, :dep_filter, fn _path -> true end))
          {:ok, ["project", project | pairs(own, blobs)] ++ ["deps" | pairs(dep_files, blobs)]}
        end
    end
  end

  defp pairs(paths, blobs), do: Enum.flat_map(paths, &[&1, blobs[&1]])

  defp own_files(".", files), do: Enum.filter(files, &hashed?/1)

  defp own_files(project, files) do
    prefix = project <> "/"

    for file <- files,
        String.starts_with?(file, prefix),
        hashed?(String.replace_prefix(file, prefix, "")),
        do: file
  end

  defp hashed?(path), do: hd(Path.split(path)) not in @unhashed

  defp dep_files(project, files, blobs, reader) do
    case walk([project], MapSet.new([project]), [], files, &Map.has_key?(blobs, &1), reader) do
      {:ok, full, narrow} ->
        named = Enum.flat_map(narrow, fn {from, dep} -> named(from, dep, files, reader) end)

        whole =
          full
          |> MapSet.delete(project)
          |> Enum.flat_map(&own_files(&1, files))

        {:ok, Enum.sort(Enum.uniq(whole ++ named))}

      :error ->
        :error
    end
  end

  defp walk([], seen, narrow, _files, _has?, _reader), do: {:ok, seen, narrow}

  defp walk([project | rest], seen, narrow, files, has?, reader) do
    case deps(project, has?, reader) do
      {:ok, deps} ->
        {full, dev} = Enum.split_with(deps, &(elem(&1, 1) == :runtime))
        new = for {dir, _} <- full, not MapSet.member?(seen, dir), uniq: true, do: dir
        narrow = narrow ++ for({dir, :dev} <- dev, do: {project, dir})
        walk(rest ++ new, MapSet.union(seen, MapSet.new(new)), narrow, files, has?, reader)

      :error ->
        :error
    end
  end

  defp deps(project, has?, reader) do
    mix = Path.join(project, "mix.exs") |> normal()

    with true <- has?.(mix),
         {:ok, text} <- reader.(mix),
         {:ok, ast} <- Code.string_to_quoted(text),
         false <- umbrella?(ast),
         {:ok, declared} <- declared(ast) do
      Enum.reduce_while(declared, {:ok, []}, fn {path, kind}, {:ok, acc} ->
        dir = normal(Path.join(project, path))

        if inside?(dir) and has?.(normal(Path.join(dir, "mix.exs"))),
          do: {:cont, {:ok, [{dir, kind} | acc]}},
          else: {:halt, :error}
      end)
    else
      _ -> :error
    end
  end

  defp umbrella?(ast) do
    {_, found} =
      Macro.prewalk(ast, false, fn
        {:apps_path, _} = node, _ -> {node, true}
        node, acc -> {node, acc}
      end)

    found
  end

  # ⚠️ A `path:` that is not a literal string cannot be read.
  defp declared(ast) do
    {_, found} =
      Macro.prewalk(ast, {:ok, []}, fn
        node, :error ->
          {node, :error}

        {name, opts} = node, {:ok, acc} when is_atom(name) and is_list(opts) ->
          {node, dep(opts, acc)}

        {:{}, _, [name, _req, opts]} = node, {:ok, acc} when is_atom(name) and is_list(opts) ->
          {node, dep(opts, acc)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp dep(opts, acc) do
    cond do
      not Keyword.keyword?(opts) -> {:ok, acc}
      Keyword.has_key?(opts, :in_umbrella) -> :error
      not Keyword.has_key?(opts, :path) -> {:ok, acc}
      is_binary(opts[:path]) -> {:ok, [{opts[:path], kind(opts)} | acc]}
      true -> :error
    end
  end

  defp kind(opts) do
    only = List.wrap(opts[:only])
    if only != [] and Enum.all?(only, &(&1 in @dev_envs)), do: :dev, else: :runtime
  end

  defp named(project, dep, files, reader) do
    {:ok, text} = reader.(normal(Path.join(project, "mix.exs")))
    literals = literals(text)
    name = Path.basename(dep)

    evaluated =
      for literal <- literals,
          candidate <- [
            normal(Path.join(project, literal)),
            deps_path(literal, name, dep)
          ],
          is_binary(candidate),
          String.starts_with?(candidate, dep <> "/"),
          candidate in files,
          do: candidate

    lib = project |> Path.join("lib/") |> normal()
    own_lib = Enum.filter(files, &String.starts_with?(&1, lib))
    used = Enum.map_join(own_lib, "\n", &read!(reader, &1))
    dep_lib = dep |> Path.join("lib/") |> normal()

    modules =
      for file <- files,
          String.starts_with?(file, dep_lib),
          String.ends_with?(file, ".ex"),
          defines = Regex.scan(~r/defmodule\s+([A-Z][\w.]*)/, read!(reader, file)),
          Enum.any?(defines, fn [_, module] -> names?(used, module) end),
          do: file

    evaluated ++ modules
  end

  defp deps_path(literal, name, dep) do
    case Regex.run(~r{(?:^|/)deps/#{Regex.escape(name)}/(.+)$}, literal) do
      [_, rest] -> normal(Path.join(dep, rest))
      nil -> nil
    end
  end

  defp names?(text, module),
    do: Regex.match?(~r/(?<![\w.])#{Regex.escape(module)}(?![\w])/, text)

  defp literals(text) do
    case Code.string_to_quoted(text) do
      {:ok, ast} ->
        {_, found} =
          Macro.prewalk(ast, [], fn
            binary, acc when is_binary(binary) -> {binary, [binary | acc]}
            node, acc -> {node, acc}
          end)

        found

      _ ->
        []
    end
  end

  defp read!(reader, path) do
    case reader.(path) do
      {:ok, text} -> text
      :error -> ""
    end
  end

  defp normal(path) do
    path
    |> Path.split()
    |> Enum.reduce([], fn
      ".", acc -> acc
      "..", [part | acc] when part != ".." -> acc
      part, acc -> [part | acc]
    end)
    |> Enum.reverse()
    |> case do
      [] -> "."
      parts -> Path.join(parts)
    end
  end

  defp inside?(dir),
    do: dir != ".." and not String.starts_with?(dir, "../") and Path.type(dir) == :relative

  defp reader(root, blobs, cache) do
    fn path ->
      case :ets.lookup(cache, path) do
        [{^path, result}] ->
          result

        [] ->
          result = blob(root, blobs[path])
          :ets.insert(cache, {path, result})
          result
      end
    end
  end

  defp blob(_root, nil), do: :error

  defp blob(root, meta) do
    [_mode, id] = String.split(meta, " ")

    case System.cmd("git", ["cat-file", "blob", id], cd: root) do
      {text, 0} -> {:ok, text}
      _ -> :error
    end
  end

  defp hash(parts),
    do: :crypto.hash(:sha256, Enum.intersperse(parts, <<0>>)) |> Base.encode16(case: :lower)
end
