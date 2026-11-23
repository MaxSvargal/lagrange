defmodule Gatehouse.Tests.Locks do
  @moduledoc """
  What a changed `mix.lock` selects (`testing/FR-1494`): each changed git
  entry whose two revisions its checkout under `deps/` holds names the
  modules of the `.ex` files the range changed; a Hex entry, an added or
  removed one, or a revision the checkout lacks selects every test of each
  app whose `mix.exs` reaches the dependency. And what the root `mix.lock`
  puts in a test's key in place of its own bytes (`testing/FR-1501`).
  """

  alias Gatehouse.RawFile
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Settings

  @git_env Enum.map(~w(GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR), &{&1, nil})

  @doc """
  `{named, selected}` for the changed `locks` of `graph` since `base`:
  `named` as `[{cause, modules}]` for the files naming one of `modules`,
  `selected` as `[{test, cause}]`. With no `base` or an unreadable lock,
  every test is selected.
  """
  def seeds(_graph, [], _base), do: {[], []}

  def seeds(graph, locks, nil),
    do: {[], for(lock <- locks, test <- graph.tests, do: {test, lock})}

  def seeds(graph, locks, base) do
    locks
    |> Enum.map(&lock_seeds(graph, &1, base))
    |> Enum.reduce({[], []}, fn {named, selected}, {n, s} -> {n ++ named, s ++ selected} end)
  end

  defp lock_seeds(graph, lock, base) do
    with {:ok, old} <- parse(git(graph.root, ["show", "#{base}:#{lock}"])),
         {:ok, new} <- parse(RawFile.read(Path.join(graph.root, lock))) do
      deps_dir = Path.join([graph.root, Path.dirname(lock), "deps"])

      changed =
        (Map.keys(old) ++ Map.keys(new))
        |> Enum.uniq()
        |> Enum.filter(&(old[&1] != new[&1]))
        |> Enum.sort()

      Enum.reduce(changed, {[], []}, fn dep, {named, selected} ->
        case modules(Path.join(deps_dir, to_string(dep)), old[dep], new[dep]) do
          {:ok, files} ->
            {named ++ for({file, mods} <- files, do: {"#{lock} #{dep}: #{file}", mods}), selected}

          {:wide, reason} ->
            cause = "#{lock} #{dep}: #{reason}"
            {named, selected ++ for(test <- dependents(graph, new, dep), do: {test, cause})}
        end
      end)
    else
      _unreadable -> {[], for(test <- graph.tests, do: {test, lock})}
    end
  end

  defp parse({:ok, source}), do: parse({source, 0})
  defp parse({:error, :enoent}), do: {:ok, %{}}

  defp parse({source, 0}) when is_binary(source) do
    with {:ok, quoted} <- Code.string_to_quoted(source, emit_warnings: false),
         {map, _binding} when is_map(map) <- Code.eval_quoted(quoted) do
      {:ok, map}
    else
      _ -> :error
    end
  rescue
    _ -> :error
  end

  defp parse({missing, status}) when is_binary(missing) and is_integer(status), do: {:ok, %{}}
  defp parse(_unreadable), do: :error

  defp modules(dir, {:git, _url, old, _old_opts}, {:git, _, new, new_opts}) do
    under = List.wrap(new_opts[:subdir])

    case git(dir, ["diff", "--name-only", "--no-renames", old, new, "--" | under]) do
      {out, 0} ->
        files =
          for file <- String.split(out, "\n", trim: true),
              Path.extname(file) == ".ex",
              mods = defined(dir, old, file) ++ defined(dir, new, file),
              mods != [],
              do: {file, Enum.uniq(mods)}

        {:ok, files}

      _ ->
        {:wide, "revision unreadable"}
    end
  end

  defp modules(_dir, old, new) when elem(old, 0) == :hex or elem(new, 0) == :hex,
    do: {:wide, "hex"}

  defp modules(_dir, nil, _new), do: {:wide, "added"}
  defp modules(_dir, _old, nil), do: {:wide, "removed"}
  defp modules(_dir, _old, _new), do: {:wide, "changed"}

  defp defined(dir, rev, file) do
    case git(dir, ["show", "#{rev}:#{file}"]) do
      {source, 0} -> Closure.defined(source)
      _ -> []
    end
  end

  @doc """
  The root `mix.lock`'s part of the keys of `graph` (`testing/FR-1501`):
  `hashes` of each entry, `files` naming for each project file the files of
  a git dependency at its locked revision that define a module it
  references, with their templates, and `apps` naming for each app
  directory the lock entries it reaches whose files `deps/` cannot show,
  such as a Hex package. An unreadable lock keys itself into every app.
  """
  def keys(graph, cache) do
    apps = graph.tests |> Enum.map(&Settings.app_dir(graph.settings, &1)) |> Enum.uniq()
    path = Path.join(graph.root, "mix.lock")

    case parse(RawFile.read(path)) do
      {:ok, lock} ->
        trees = for {name, entry} <- lock, tree = tree(graph.root, name, entry), do: tree
        git = MapSet.new(trees, &elem(&1, 0))

        wide =
          for {name, entry} <- lock,
              not MapSet.member?(git, to_string(name)),
              into: %{},
              do: {to_string(name), {"mix.lock #{name}", sha256(:erlang.term_to_binary(entry))}}

        {hashes, defs, owned} = dep_files(trees, cache)
        reached = reached(graph, lock)

        %{
          hashes: Map.merge(hashes, Map.new(Map.values(wide))),
          files: referencing(graph.names, defs, owned),
          apps:
            Map.new(apps, fn app ->
              {app, for({name, {entry, _}} <- wide, reaches?(reached[app], name), do: entry)}
            end)
        }

      :error ->
        hash = path |> RawFile.read() |> :erlang.term_to_binary() |> sha256()
        %{hashes: %{"mix.lock" => hash}, files: %{}, apps: Map.new(apps, &{&1, ["mix.lock"]})}
    end
  end

  # `{name, dir, rev, [{path, blob}]}` of a git entry whose checkout holds
  # its revision.
  defp tree(root, name, {:git, _url, rev, opts}) when is_list(opts) do
    dir = Path.join([root, "deps", to_string(name)])

    case git(dir, ["ls-tree", "-r", "-z", rev, "--" | List.wrap(opts[:subdir])]) do
      {out, 0} ->
        blobs =
          for line <- String.split(out, <<0>>, trim: true),
              [meta, path] = String.split(line, "\t", parts: 2),
              [_mode, "blob", blob] <- [String.split(meta, " ")],
              do: {path, blob}

        {to_string(name), dir, rev, blobs}

      _ ->
        nil
    end
  end

  defp tree(_root, _name, _entry), do: nil

  @templates ~w(.heex .eex)

  # Each dependency file's hash, the files defining each module, and each
  # `.ex` file with the templates beside or embedded in it: one named like
  # it, one its `embed_templates` matches, one a string of it names. A
  # template none of them claims counts for every `.ex` file of its
  # directory, else of its dependency.
  defp dep_files(trees, cache) do
    sources =
      for {name, dir, rev, blobs} <- trees,
          {path, blob} <- blobs,
          Path.extname(path) == ".ex",
          do: {"deps/#{name}/#{path}", {blob, fn -> source(dir, rev, path, blob) end}}

    scans = Closure.source_scans(Enum.map(sources, &elem(&1, 1)), cache)
    scan_of = Map.new(sources, fn {key, {blob, _read}} -> {key, scans[blob]} end)

    hashes =
      for {name, _dir, _rev, blobs} <- trees,
          {path, blob} <- blobs,
          Path.extname(path) in [".ex" | @templates],
          into: %{},
          do: {"deps/#{name}/#{path}", blob}

    defs =
      for({key, scan} <- scan_of, module <- scan.defs, do: {module, key})
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    templates = for {key, _} <- hashes, Path.extname(key) in @templates, do: key
    {hashes, defs, owners(scan_of, templates)}
  end

  defp owners(scan_of, templates) do
    listed = MapSet.new(templates)
    by_stem = Enum.group_by(templates, &{Path.dirname(&1), stem(&1)})

    claims =
      for {source, scan} <- scan_of,
          template <- claimed(source, scan, templates, listed, by_stem),
          do: {template, source}

    claimed = MapSet.new(claims, &elem(&1, 0))
    by_dir = scan_of |> Map.keys() |> Enum.group_by(&Path.dirname/1)
    by_dep = scan_of |> Map.keys() |> Enum.group_by(&dep_of/1)

    unclaimed =
      for template <- templates,
          not MapSet.member?(claimed, template),
          source <- by_dir[Path.dirname(template)] || by_dep[dep_of(template)] || [],
          do: {template, source}

    Enum.group_by(claims ++ unclaimed, &elem(&1, 1), &elem(&1, 0))
  end

  defp claimed(source, scan, templates, listed, by_stem) do
    dir = Path.dirname(source)

    embedded =
      case scan.embeds do
        [] ->
          []

        globs ->
          regex = Gatehouse.Glob.to_regex(Enum.map(globs, &(Path.join(dir, &1) <> ".{heex,eex}")))
          Enum.filter(templates, &Regex.match?(regex, &1))
      end

    named =
      for literal <- scan.strings,
          path <- [within(dir, literal), within(dep_of(source), literal)],
          MapSet.member?(listed, path),
          do: path

    Map.get(by_stem, {dir, Path.basename(source, ".ex")}, []) ++ embedded ++ named
  end

  defp stem(path), do: path |> Path.basename() |> String.split(".") |> hd()
  defp dep_of(path), do: path |> Path.split() |> Enum.take(2) |> Path.join()

  defp within(dir, literal), do: literal |> Path.expand("/" <> dir) |> Path.relative_to("/")

  defp referencing(names, defs, owned) do
    for {file, refs} <- names,
        keys = Enum.flat_map(refs, &Closure.resolve(&1, defs)),
        keys != [],
        into: %{} do
      {file, keys |> Enum.flat_map(&[&1 | Map.get(owned, &1, [])]) |> Enum.uniq()}
    end
  end

  # The file's bytes from the checkout when they are the revision's blob,
  # else from git.
  defp source(dir, rev, path, blob) do
    with {:ok, body} <- RawFile.read(Path.join(dir, path)),
         ^blob <- git_blob(body) do
      body
    else
      _ ->
        case git(dir, ["show", "#{rev}:#{path}"]) do
          {body, 0} -> body
          _ -> ""
        end
    end
  end

  defp git_blob(body),
    do: :crypto.hash(:sha, ["blob ", Integer.to_string(byte_size(body)), 0, body]) |> hex()

  defp sha256(body), do: :crypto.hash(:sha256, body) |> hex()
  defp hex(digest), do: Base.encode16(digest, case: :lower)

  defp dependents(graph, lock, dep) do
    reached = reached(graph, lock)

    Enum.filter(
      graph.tests,
      &reaches?(reached[Settings.app_dir(graph.settings, &1)], to_string(dep))
    )
  end

  defp reaches?(:unreadable, _dep), do: true
  defp reaches?(names, dep), do: MapSet.member?(names, dep)

  # Each app directory of the tests with the dependencies its `mix.exs`
  # names, directly or through a sibling app, a lock entry or a git
  # checkout; `:unreadable` for an app without one.
  defp reached(graph, lock) do
    apps = graph.tests |> Enum.map(&Settings.app_dir(graph.settings, &1)) |> Enum.uniq()
    named = Map.new(apps, &{&1, names(graph.root, Settings.in_app(&1, "mix.exs"))})
    siblings = for {app, names} <- named, app != "", do: {Path.basename(app), names}

    requires =
      Map.new(lock, fn {name, entry} -> {to_string(name), requires(graph.root, name, entry)} end)
      |> Map.merge(Map.new(siblings), fn _name, a, b -> a ++ b end)

    Map.new(named, fn
      {app, :unreadable} -> {app, :unreadable}
      {app, names} -> {app, forward(requires, MapSet.new(names), names)}
    end)
  end

  defp forward(_requires, seen, []), do: seen

  defp forward(requires, seen, [name | rest]) do
    next =
      case Map.get(requires, name, []) do
        needs when is_list(needs) -> Enum.reject(needs, &MapSet.member?(seen, &1))
        :unreadable -> []
      end

    forward(requires, Enum.reduce(next, seen, &MapSet.put(&2, &1)), next ++ rest)
  end

  defp requires(_root, _name, entry) when elem(entry, 0) == :hex and tuple_size(entry) > 5,
    do: for({dep, _req, _opts} <- elem(entry, 5), do: to_string(dep))

  defp requires(root, name, entry) do
    subdir =
      case entry do
        {:git, _url, _rev, opts} when is_list(opts) -> opts[:subdir]
        _other -> nil
      end

    case names(root, Path.join(["deps", to_string(name) | List.wrap(subdir)] ++ ["mix.exs"])) do
      :unreadable -> []
      names -> names
    end
  end

  defp names(root, mix_exs) do
    case RawFile.read(Path.join(root, mix_exs)) do
      {:ok, body} ->
        tuples = Regex.scan(~r/\{\s*:(\w+)\s*,/, body, capture: :all_but_first)
        paths = Regex.scan(~r{deps/(\w+)}, body, capture: :all_but_first)
        tuples |> Kernel.++(paths) |> List.flatten() |> Enum.uniq()

      {:error, _} ->
        :unreadable
    end
  end

  defp git(dir, args) do
    if RawFile.exists?(Path.join(dir, ".git")),
      do:
        System.cmd(RawFile.executable("git"), args,
          cd: dir,
          env: @git_env,
          stderr_to_stdout: true
        ),
      else: {"", 1}
  end
end
