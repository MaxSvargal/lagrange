defmodule Gatehouse.SourceRules do
  @moduledoc """
  Rules about source text, run as one gate step. A rule module implements
  `rules/0`, returning `%{name:, check:}` rows; `check` takes the project
  root and returns `%{file:, line:, message:}` findings. The functions below
  build the common rules: a match only some files may hold, a match a file
  must hold, a match no file may hold, over line, regex and AST matchers.
  """
  @moduledoc tier: :extension

  @callback rules() :: [%{name: String.t(), check: (Path.t() -> [map()])}]

  @scan {__MODULE__, :scan}

  @type finding :: %{file: String.t(), line: pos_integer() | nil, message: String.t()}

  @doc """
  Every rule's findings of `modules` over `root`, each carrying its rule's
  name. `exclude:` the path regexes no rule scans; `config_root:` the root
  whose `.gatehouse.exs` the rules read, else `Gatehouse.Config.root/0`;
  `heap_cap:` the bytes each rule may hold, else `Gatehouse.Capped.cap(:rule)`.
  A rule killed over
  its cap is a finding naming it and the cap (`verification/FR-904`).
  """
  def findings(modules, root, opts \\ []) do
    scan = prepare(modules, opts)

    Gatehouse.SourceCache.memoized(fn memo ->
      modules
      |> Task.async_stream(
        fn module ->
          Process.put(@scan, scan)

          for rule <- module.rules(),
              finding <- capped(rule, root, memo, scan, opts[:heap_cap]),
              do: Map.put(finding, :rule, rule.name)
        end,
        timeout: :infinity
      )
      |> Enum.flat_map(fn {:ok, found} -> found end)
    end)
  end

  defp capped(rule, root, memo, scan, cap) do
    cap = cap || Gatehouse.Capped.cap(:rule)

    check = fn ->
      Process.put(@scan, scan)
      Gatehouse.SourceCache.memoized(memo, fn -> rule.check.(root) end)
    end

    case Gatehouse.Capped.run(check, cap) do
      {:ok, found, _peak} ->
        found

      {:killed, _peak} ->
        [
          %{
            file: "",
            line: nil,
            message: "killed over its heap cap of #{Gatehouse.Capped.mb(cap)} MB"
          }
        ]

      {:exit, {error, stack}} when is_exception(error) ->
        reraise error, stack

      {:exit, reason} ->
        exit(reason)
    end
  end

  @doc "The findings of the rule named `name` among `modules` over `root`."
  def findings(modules, root, name, opts) do
    prepare(modules, opts)

    for module <- modules,
        %{name: ^name} = rule <- module.rules(),
        finding <- rule.check.(root),
        do: finding
  end

  @doc """
  Runs every rule of `modules` over `root`; prints each finding marked
  `report: true`, returning them as `{:warned, text}`, and raises naming each
  other one.
  """
  def main(modules, root, opts \\ []) do
    found = findings(modules, root, opts)
    Gatehouse.SourceCache.save()
    {reported, hard} = Enum.split_with(found, &Map.get(&1, :report, false))

    for f <- reported, do: Mix.shell().info([:yellow, "  reported: " <> describe(f)])

    case hard do
      [] ->
        Mix.shell().info("source_rules: #{length(names(modules))} rules hold")
        Gatehouse.Gates.reported(Enum.map(reported, &describe/1))

      hard ->
        Mix.raise(
          "source_rules: #{length(hard)} findings\n" <>
            Enum.map_join(hard, "\n", &("  " <> describe(&1)))
        )
    end
  end

  defp describe(f), do: "#{f.file}#{if f.line, do: ":#{f.line}"}: #{f.rule}: #{f.message}"

  @doc """
  Runs `main/3` over the rule modules `source_rules: [modules:]` in `root`'s
  `.gatehouse.exs` names, leaving out the paths matching its `exclude:`
  regexes. Under `gates: [preset: :product]` it also runs the rule modules
  each dependency lists in its `:gatehouse_source_rules` application env
  (`testing/FR-1136`). An unset section runs no rule.
  """
  def run(root \\ Gatehouse.Config.root()) do
    section = Gatehouse.Config.section(:source_rules, root)
    modules = Enum.uniq(Keyword.get(section, :modules, []) ++ preset_modules(root))
    Enum.each(modules, &Code.ensure_loaded!/1)
    main(modules, root, exclude: section[:exclude], config_root: root)
  end

  @doc "The rule modules the dependencies ship to a project under the product preset."
  def preset_modules(root \\ Gatehouse.Config.root()) do
    case Gatehouse.Config.get(:gates, nil, root) do
      gates when is_list(gates) and gates != [] ->
        if Keyword.get(gates, :preset) == :product, do: shipped(), else: []

      _module ->
        []
    end
  end

  defp shipped do
    for app <- [Mix.Project.config()[:app] | Map.keys(Mix.Project.deps_paths())],
        app != nil,
        Application.load(app) in [:ok, {:error, {:already_loaded, app}}],
        module <- Application.get_env(app, :gatehouse_source_rules, []),
        Code.ensure_loaded?(module),
        do: module
  end

  @doc """
  Whether `run/1` finds its rule modules with no compile of this project (`deployment/FR-9364`):
  each one `root` names is built from the sources of its application as they are now, `root` ships
  none, and each dependency that does is built.
  """
  def built?(root \\ Gatehouse.Config.root()) do
    current?(Keyword.get(Gatehouse.Config.section(:source_rules, root), :modules, [])) and
      not ships?(root) and
      Enum.all?(Mix.Project.deps_paths(), fn {app, path} ->
        not ships?(path) or Application.load(app) in [:ok, {:error, {:already_loaded, app}}]
      end)
  end

  defp current?(modules) do
    Enum.all?(modules, &Code.ensure_loaded?/1) and
      modules |> MapSet.new(&app_dir/1) |> Enum.all?(&unchanged?/1)
  end

  defp app_dir(module), do: module |> :code.which() |> Path.dirname() |> Path.dirname()

  # The time of the manifest is the start of the compile that wrote it.
  defp unchanged?(dir) do
    app = Enum.find(Map.keys(Mix.Project.deps_paths()), &(to_string(&1) == Path.basename(dir)))

    with path when path != nil <- Mix.Project.deps_paths()[app],
         {:ok, %{mtime: built}} <- File.stat(Path.join(dir, ".mix/compile.elixir")) do
      path
      |> listed("lib/**/*.ex", excluded: true)
      |> Enum.all?(&match?({:ok, %{mtime: t}} when t <= built, File.stat(Path.join(path, &1))))
    else
      _ -> false
    end
  end

  defp ships?(path) do
    case File.read(Path.join(path, "mix.exs")) do
      {:ok, text} -> text =~ "gatehouse_source_rules:"
      _ -> false
    end
  end

  @doc "The names of the rules of `modules`."
  def names(modules), do: for(module <- modules, rule <- module.rules(), do: rule.name)

  @doc "The `source_rules:` section of `.gatehouse.exs`, which the shipped rule modules read."
  def config, do: Gatehouse.Config.section(:source_rules, config_root())

  @doc """
  The files the seams file under `config`'s `seams:` permits the rule `name`,
  a list or a map of file to reason; `[]` when it has no row. The path is
  relative to the project root.
  """
  def seam(config, name) do
    case config[:seams] do
      nil ->
        []

      path ->
        {seams, _binding} = Code.eval_file(config_path(path))
        Map.get(seams, name, [])
    end
  end

  @doc "`rel` under the root whose `.gatehouse.exs` the rules read."
  def config_path(rel), do: Path.expand(rel, config_root())

  defp prepare(modules, opts) do
    digest = :erlang.md5(Enum.map(modules, & &1.module_info(:md5)))

    scan = %{
      digest: digest,
      exclude: List.wrap(opts[:exclude]),
      root: opts[:config_root] || Gatehouse.Config.root()
    }

    Process.put(@scan, scan)
    scan
  end

  @doc """
  The paths matching `globs` under `root`, relative to it, a glob that leaves
  `root` with `..`, and sorted. A glob with `**` lists its literal base
  through git, tracked and untracked but not ignored, or through `find`
  outside a checkout; neither follows a symlink (`verification/FR-901`).
  """
  def files(root, globs) do
    globs
    |> List.wrap()
    |> Enum.flat_map(
      &Gatehouse.SourceCache.once({:wildcard, Path.join(root, &1)}, fn _ -> walk(root, &1) end)
    )
    |> Enum.map(&Path.relative_to(&1, root, force: true))
    |> Enum.reject(&excluded?/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc false
  def walk(root, glob) do
    if String.contains?(glob, "**") do
      {base, rest} = split_base(glob)
      dir = Path.expand(base, root)
      regex = Gatehouse.Glob.to_regex(rest)

      dots? = dotted?(rest)

      listed = Gatehouse.SourceCache.once({:walk, dir}, fn {:walk, dir} -> list_dir(dir) end)

      for {rel, dotted} <- listed,
          dots? or not dotted,
          Regex.match?(regex, rel),
          do: Path.join(dir, rel)
    else
      Path.wildcard(Path.join(root, glob))
    end
  end

  defp dotted?(path), do: path |> Path.split() |> Enum.any?(&String.starts_with?(&1, "."))

  defp split_base(glob) do
    {base, rest} =
      glob |> Path.split() |> Enum.split_while(&(not String.contains?(&1, ["*", "?", "{", "["])))

    {if(base == [], do: ".", else: Path.join(base)), Path.join(rest)}
  end

  defp list_dir(dir), do: for(rel <- dir_files(dir), do: {rel, dotted?(rel)})

  # A directory takes its files by its prefix from the run's one listing of the repository
  # git finds from it (`testing/FR-1055`). It lists itself inside a nested repository,
  # under a directory git ignores, when the prefix holds no file, and outside a run; a
  # directory no repository holds is listed by `find`.
  defp dir_files(dir) do
    top = System.get_env("GIT_DIR") == nil and top(dir)

    cond do
      top == nil -> if File.dir?(dir), do: find(dir), else: []
      is_binary(top) and Gatehouse.SourceCache.memoized?() -> shared_files(top, dir)
      true -> list(dir).files
    end
  end

  # ⚠️ Without a process: git stops below a `GIT_CEILING_DIRECTORIES` entry.
  defp top(dir) do
    ceilings =
      for dir <- String.split(System.get_env("GIT_CEILING_DIRECTORIES", ""), ":", trim: true),
          do: Path.expand(dir)

    top(dir, ceilings)
  end

  defp top(dir, ceilings) do
    parent = Path.dirname(dir)

    cond do
      git_dir?(Path.join(dir, ".git")) -> dir
      parent == dir or parent in ceilings -> nil
      true -> top(parent, ceilings)
    end
  end

  # As git: a `.git` file names a repository elsewhere, a `.git` directory without
  # `HEAD` is passed over (`gates/FR-1999`).
  defp git_dir?(path), do: File.regular?(path) or File.regular?(Path.join(path, "HEAD"))

  defp shared_files(top, dir) do
    prefix = if dir == top, do: "", else: Path.relative_to(dir, top) <> "/"

    with %{git?: true} = listing <- listing(top),
         false <- Enum.any?(listing.own ++ ignored_dirs(top, listing), &own?(prefix, &1)),
         [_ | _] = files <- under(listing.files, prefix) do
      files
    else
      _own -> list(dir).files
    end
  end

  # The tracked directories git ignores: only a directory taking its files by prefix asks.
  defp ignored_dirs(top, listing) do
    Gatehouse.SourceCache.once({:ignored, top}, fn {:ignored, top} ->
      top |> ignored(listing.tracked) |> Enum.map(&(&1 <> "/"))
    end)
  end

  defp own?(prefix, dir), do: String.starts_with?(prefix, dir)

  defp under(files, ""), do: files

  defp under(files, prefix) do
    size = byte_size(prefix)
    for <<^prefix::binary-size(^size), rel::binary>> <- files, do: rel
  end

  # `objects`: the object id of each tracked file git does not report modified,
  # by path, for `Gatehouse.SourceCache.fetch/4` (`verification/FR-1308`).
  defp listing(top) do
    if Gatehouse.SourceCache.memoized?(),
      do: Gatehouse.SourceCache.once({:listing, top}, fn {:listing, top} -> list(top) end),
      else: list(top)
  end

  defp list(dir) do
    with true <- File.dir?(dir),
         {out, 0} <-
           git(dir, ~w(ls-files -z -t --stage --cached --modified --others --exclude-standard)),
         false <- match?({_, 0}, git(dir, ~w(check-ignore -q .))) do
      git_files(dir, out)
    else
      false -> %{git?: false, files: [], objects: %{}, own: [], tracked: []}
      _find -> %{git?: false, files: find(dir), objects: %{}, own: [], tracked: []}
    end
  end

  defp dirs(paths) do
    paths
    |> Enum.flat_map(fn path -> path |> Path.split() |> Enum.drop(-1) |> prefixes() end)
    |> Enum.uniq()
  end

  defp prefixes(parts),
    do: parts |> Enum.scan(&Path.join(&2, &1)) |> Enum.reverse()

  # ⚠️ The paths go through a file: an argument cannot hold the NUL that ends each.
  defp ignored(dir, tracked) do
    Gatehouse.TempPath.with_path("gatehouse-ignored", fn input ->
      File.write!(input, Enum.map_join(dirs(tracked), &(&1 <> <<0>>)))

      case System.cmd("sh", ["-c", "exec git check-ignore --stdin -z < \"$1\"", "sh", input],
             cd: dir,
             stderr_to_stdout: true,
             env: [{"LC_ALL", "C"}]
           ) do
        {out, 0} -> String.split(out, <<0>>, trim: true)
        _none -> []
      end
    end)
  end

  # `ls-files -t` tags an index entry `H` (or `S`, `M`, `R`, `K`), a modified one `C` and
  # an untracked one `?`; an untracked path ending in `/` is a nested repository, as is a
  # gitlink.
  # ⚠️ Only links, modified and untracked paths take a `stat`: a call per path to the VM's
  # one file server stalls a loaded suite.
  defp git_files(dir, out) do
    rows =
      for row <- String.split(out, <<0>>, trim: true),
          <<tag::binary-size(1), " ", rest::binary>> <- [row],
          do: {tag, rest}

    changed = changed(rows)
    entries = entries(rows)
    kept = for {_, _, _, path} = entry <- entries, path not in changed, do: entry
    regular = for {mode, _, _, path} <- kept, mode in ["100644", "100755"], do: path

    objects =
      for {mode, object, "0", path} <- kept,
          mode in ["100644", "100755"],
          into: %{},
          do: {path, object}

    linked = for {"120000", _, _, path} <- kept, do: path
    checked = Enum.filter(linked ++ MapSet.to_list(changed), &File.regular?(Path.join(dir, &1)))

    nested =
      for(path <- changed, String.ends_with?(path, "/"), do: path) ++
        for {"160000", _, _, path} <- entries, do: path <> "/"

    %{
      git?: true,
      files: Enum.sort(Enum.uniq(regular ++ checked)),
      objects: objects,
      own: nested,
      tracked: for({_, _, _, path} <- entries, do: path)
    }
  end

  defp changed(rows) do
    Enum.reduce(rows, MapSet.new(), fn
      {"?", path}, acc -> MapSet.put(acc, path)
      {"C", rest}, acc -> MapSet.put(acc, rest |> String.split("\t", parts: 2) |> List.last())
      _row, acc -> acc
    end)
  end

  # `<mode> <object> <stage>\t<path>`, an entry of `ls-files --stage`.
  defp entries(rows) do
    for {tag, rest} <- rows,
        tag not in ["C", "?"],
        [meta, path] <- [String.split(rest, "\t", parts: 2)],
        [mode, object, stage] <- [String.split(meta, " ")],
        do: {mode, object, stage, path}
  end

  defp find(dir) do
    {out, _} = System.cmd("find", [".", "-type", "f"], cd: dir, stderr_to_stdout: true)
    for "./" <> rel <- String.split(out, "\n", trim: true), do: rel
  end

  defp git(dir, args),
    do: System.cmd("git", args, cd: dir, stderr_to_stdout: true, env: [{"LC_ALL", "C"}])

  @doc """
  The files git lists under `root`, tracked or untracked but not ignored,
  matching `globs` (`Gatehouse.Glob`), relative and sorted: `files/2` for a
  glob whose walk would enter ignored trees or follow their symlinks. Outside
  a checkout it walks `root` without following a symlink.
  `excluded: true` also keeps what the scan's `exclude:` leaves out, for a rule
  about every tracked line rather than shipped code.
  """
  def listed(root, globs, opts \\ []) do
    regex = Gatehouse.Glob.to_regex(globs)

    %{files: files, objects: objects} = listing(Path.expand(root))

    Gatehouse.SourceCache.objects(root, objects)

    prefixes = for glob <- List.wrap(globs), do: literal_prefix(glob)

    files
    |> Enum.filter(&(String.starts_with?(&1, prefixes) and Regex.match?(regex, &1)))
    |> Enum.reject(&(!opts[:excluded] && excluded?(&1)))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp literal_prefix(glob) when is_binary(glob),
    do: glob |> String.split(["*", "?", "{"], parts: 2) |> hd()

  defp literal_prefix(_regex), do: ""

  @doc """
  `matcher`'s lines in the file at `rel`, cached by its blob, the rule set's
  hash and this module's own, in the cache every worktree of the repository
  shares: `matcher` must be a function of the file's bytes alone (`gates/FR-071`).
  """
  def lines(root, rel, key, matcher) do
    path = Path.join(root, rel)

    if File.regular?(path, [:raw]),
      do: Gatehouse.SourceCache.fetch(__MODULE__, {key, digest()}, path, matcher, portable: true),
      else: []
  end

  defp digest, do: scan().digest

  defp excluded?(path), do: Enum.any?(scan().exclude, &Regex.match?(&1, path))

  defp scan, do: Process.get(@scan, %{digest: <<>>, exclude: []})

  defp config_root, do: Map.get(scan(), :root) || Gatehouse.Config.root()

  @doc """
  A rule that only the `allowed` files match. `exact: true` also reports an
  allowed file that no longer matches; `skip:` names files not scanned.
  """
  def only_in(name, globs, matcher, allowed, message, opts \\ []) do
    allowed = if is_map(allowed), do: Map.keys(allowed), else: allowed

    check = fn root ->
      scanned = files(root, globs) -- Keyword.get(opts, :skip, [])

      matched =
        for rel <- scanned,
            lines = lines(root, rel, {name, message}, matcher),
            lines != [],
            do: {rel, hd(lines)}

      strays =
        for {rel, line} <- matched,
            rel not in allowed,
            do: %{file: rel, line: line, message: message}

      stale =
        if opts[:exact] do
          names = Enum.map(matched, &elem(&1, 0))

          for rel <- allowed,
              rel not in names,
              do: %{file: rel, line: nil, message: "permitted, but no longer matches; drop it"}
        else
          []
        end

      strays ++ stale
    end

    %{name: name, check: check}
  end

  @doc "A rule that the file at `rel` matches `matcher` exactly `count` times, or at least once."
  def requires(name, rel, matcher, message, count \\ :some) do
    check = fn root ->
      found = length(lines(root, rel, {name, message}, matcher))

      if (count == :some and found > 0) or found == count,
        do: [],
        else: [%{file: rel, line: nil, message: message}]
    end

    %{name: name, check: check}
  end

  @doc "A rule that no file in `globs` matches `matcher`."
  def forbids(name, globs, matcher, message, opts \\ []),
    do: only_in(name, globs, matcher, [], message, opts)

  @doc "A rule whose check is `fun.(root)`."
  def rule(name, fun), do: %{name: name, check: fun}

  alias Gatehouse.SourceRules.Matchers

  @doc "A matcher: the lines containing any of `strings`."
  defdelegate text(strings), to: Matchers

  @doc "A matcher: the lines each match of `regex` starts on."
  defdelegate re(regex), to: Matchers

  @doc "A matcher: the lines of the AST nodes `pred` holds for; prose is not code."
  defdelegate ast(pred), to: Matchers

  @doc "`matcher` over the code of a source: its leading heredoc and its comment lines blanked."
  defdelegate code(matcher), to: Matchers

  @doc "`matcher` over the text between `from` and `to` (`nil`: the end), or `[1]` when either is missing."
  defdelegate section(from, to, matcher), to: Matchers

  @doc "The text between `from` and `to` in `source` with its starting line offset, or `nil`."
  defdelegate cut(source, from, to), to: Matchers

  @doc "`source` with its first heredoc and its comment lines blank, line numbers kept."
  defdelegate code_of(source), to: Matchers
end
