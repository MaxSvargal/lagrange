defmodule Gatehouse.Tests.Closure do
  @moduledoc """
  Each test file's closure: the project files whose change can change its
  outcome, the tests a diff selects and the content key a pass is recorded
  under. A string literal naming a project file, or a glob without `**`, is
  an edge to the files it names. A module named inside a router `scope`
  is also an edge to it under the scope's alias. A test that declares
  `@moduletag closure: :tree` scans the source tree, so its closure holds
  every source file. A test that lists the project tree (a tagged one, or one
  with a line `Settings`' `walk` matches) also holds the tree's listing, the
  paths of every source and test file: adding, removing or renaming one moves
  its key and selects it (`testing/FR-1624`).
  A `# guards: PATH` line naming a project file or directory, relative to
  the test's directory or one above it, is an edge to the files under it.
  Which files are sources, tests and globals comes from `tests:` in
  `.gatehouse.exs` (`Gatehouse.Tests.Settings`). A config data file or a
  `test/support` module that only a glob of `globals` matches is no global
  once a scanned file names it, and a literal naming a directory under
  `config` is an edge to its files (`testing/FR-1592`).

  Every function taking `opts` accepts `ports: %{port => implementation}` in
  place of reading the ports file and the test configuration, and
  `settings:` in place of reading `.gatehouse.exs`.
  """
  @moduledoc tier: :public

  alias Gatehouse.CodeLinks
  alias Gatehouse.RawFile
  alias Gatehouse.Tests.Reach
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.Unrecorded

  @scan 6
  @dep_scan {@scan, :refs}
  @reach_scan 12

  defmodule Graph do
    @moduledoc "The reference graph of one tree, built once per invocation."
    defstruct [
      :root,
      :settings,
      tests: [],
      edges: %{},
      globals: [],
      names: %{},
      defs: %{},
      hashes: %{},
      deps: %{files: %{}, apps: %{}},
      mode: :module,
      reach: nil,
      links: nil,
      tree: [],
      walkers: [],
      opts: []
    ]
  end

  @doc "Each file's direct edges to other repository files."
  def references(root, opts \\ []), do: build(root, opts).edges

  def closure(root, test, opts \\ []), do: root |> build(opts) |> closure_in(test)

  def key(root, test, opts \\ []) do
    graph = build(root, opts)
    graph |> keys_in([test]) |> Map.fetch!(test)
  end

  @doc "`[{test, changed file that selects it}]`, sorted by test."
  def affected(root, changed, opts \\ []), do: root |> build(opts) |> affected_in(changed, opts)

  @doc "The test files whose key has no recorded pass in `store`."
  def unpassed(root, store, opts \\ []), do: root |> build(opts) |> unpassed_in(store)

  def machine_global?(%Graph{root: root, settings: settings}, test) do
    Regex.match?(settings.serial, RawFile.read!(Path.join(root, test)))
  end

  @doc """
  Whether `test` cannot run beside another seed of itself: it is machine-global,
  carries a shared tag, drives the Docker sandbox, or runs `mix test` in a child.
  """
  def shares_the_machine?(%Graph{root: root, settings: settings} = graph, test) do
    machine_global?(graph, test) or
      Regex.match?(settings.shared, RawFile.read!(Path.join(root, test)))
  end

  @doc "Whether `path` is a test-tree file other than a test helper."
  def test_tree?(path, settings \\ Settings.get()), do: Settings.test_tree?(settings, path)

  @doc "The project-relative app directory a test file runs in."
  def app_dir(test, settings \\ Settings.get()), do: Settings.app_dir(settings, test)

  # Every key holds the evaluated `tests:` section as one entry, so an edit
  # elsewhere in `.gatehouse.exs` moves no key (`testing/FR-001`).
  @settings_entry ".gatehouse.exs tests:"

  # A tree walker's key holds the paths of every source and test file as one
  # entry (`testing/FR-1624`).
  @listing_entry "tree listing:"

  @doc """
  The graph of `root`. `cache:` names a file holding each source's parse by
  content hash, read before and rewritten after. The node graph passes
  `store:`, `links:` and `compile:` to `Gatehouse.CodeLinks.graph/2`.
  """
  def build(root, opts \\ []) do
    settings = Keyword.get_lazy(opts, :settings, fn -> Settings.get(root) end)
    files = files(root)
    sources = Enum.filter(files, &Settings.source?(settings, &1))
    tests = Enum.filter(files, &Settings.test?(settings, &1))
    globals = Enum.filter(files, &Settings.global?(settings, &1))
    listed = MapSet.new(files)

    helpers =
      for test <- tests,
          helper = Settings.in_app(Settings.app_dir(settings, test), "test/test_helper.exs"),
          MapSet.member?(listed, helper),
          uniq: true,
          do: helper

    scanned = Enum.uniq(sources ++ tests ++ helpers)
    hashes = hash_all(Enum.uniq(scanned ++ globals), root)
    {tree, walkers} = tree_and_walkers(root, settings, tests)

    hashes =
      hashes
      |> Map.put(@settings_entry, settings.digest)
      |> Map.put(@listing_entry, listing_digest(sources ++ tests))

    graph = %Graph{
      root: root,
      settings: settings,
      tests: tests,
      globals: [@settings_entry | globals],
      hashes: hashes,
      tree: tree,
      walkers: walkers,
      opts: opts
    }

    graph =
      case Keyword.get_lazy(opts, :mode, fn -> mode(settings) end) do
        :module -> build_modules(graph, files, sources, scanned, hashes, opts)
        :node -> build_nodes(graph, files, sources, scanned, hashes, opts)
      end
      |> narrow_globals()

    {dep_hashes, deps} = graph |> Gatehouse.Tests.Locks.keys(opts[:cache]) |> Map.pop!(:hashes)
    %Graph{graph | hashes: Map.merge(graph.hashes, dep_hashes), deps: deps}
  end

  # `testing/FR-1592`: a config data file or a test support module that only a
  # glob of `globals` matches, and that a scanned file names, is a global no
  # more: it selects and keys the tests that reach it. One that a kept global
  # names stays global, since every test reaches that global.
  defp narrow_globals(%Graph{} = graph) do
    named = for {_from, tos} <- graph.edges, to <- tos, into: MapSet.new(), do: to

    {narrowed, kept} =
      Enum.split_with(
        graph.globals,
        &(MapSet.member?(named, &1) and narrowable?(graph.settings, &1))
      )

    wide = named_by(graph.root, kept)
    dropped = MapSet.new(Enum.reject(narrowed, &named_in?(&1, wide)))
    %Graph{graph | globals: Enum.reject(graph.globals, &MapSet.member?(dropped, &1))}
  end

  defp narrowable?(settings, path) do
    parts = Path.split(path)

    path not in settings.declared_globals and
      (("config" in parts and Path.extname(path) not in [".ex", ".exs"]) or
         (["test", "support"] in Enum.chunk_every(parts, 2, 1) and
            Settings.source?(settings, path)))
  end

  defp named_by(root, globals) do
    for global <- globals,
        Path.extname(global) in [".ex", ".exs"],
        {:ok, source} <- [RawFile.read(Path.join(root, global))],
        [_, literal] <- Regex.scan(~r/"([^"\s]+)"/, source),
        String.contains?(literal, "/") or Path.extname(literal) != "",
        base <- [Path.dirname(Path.join(root, global)), root],
        rel = Path.relative_to(Path.expand(literal, base), Path.expand(root)),
        not String.starts_with?(rel, ["/", ".."]),
        into: MapSet.new(),
        do: rel
  end

  defp named_in?(path, wide),
    do: Enum.any?(wide, &(&1 == path or String.starts_with?(path, &1 <> "/")))

  # The dependency entries of the key of `test` whose closure holds `files`
  # (`testing/FR-1501`).
  defp dep_paths(%Graph{deps: deps, settings: settings}, test, files) do
    Map.get(deps.apps, Settings.app_dir(settings, test), []) ++
      Enum.flat_map(files, &Map.get(deps.files, &1, []))
  end

  # The closure mode `GATEHOUSE_CLOSURE` names, else the one of the settings
  # (`testing/FR-1298`). Public for its test.
  @doc false
  def mode(settings, value \\ Gatehouse.Config.env("GATEHOUSE_CLOSURE")) do
    case value do
      v when v in [nil, ""] -> settings.closure
      "node" -> :node
      "module" -> :module
      other -> raise ArgumentError, "GATEHOUSE_CLOSURE is node or module, got #{inspect(other)}"
    end
  end

  defp build_nodes(%Graph{} = graph, files, sources, scanned, hashes, opts) do
    root = graph.root
    scans = reach_all(root, scanned, hashes, opts[:cache])
    wiring = wiring(root, graph.settings, opts)

    reach =
      Reach.graph(%{
        root: root,
        files: files,
        scans: scans,
        wiring: wiring,
        inert_uses: graph.settings.inert_uses
      })

    cache = opts[:cache] && opts[:cache] <> ".modules"
    modules = module_edges(graph, files, sources, scanned, hashes, wiring, cache)
    links = CodeLinks.graph(%Graph{graph | reach: reach, edges: modules.edges}, opts)
    reach = %{reach | edges: Map.new(links.links, fn {from, tos} -> {from, Map.keys(tos)} end)}

    edges =
      for {from, tos} <- reach.edges,
          [file] = Reach.file_of(from),
          to <- tos,
          [other] = Reach.file_of(to),
          other != file,
          reduce: %{} do
        acc -> Map.update(acc, file, [other], &[other | &1])
      end

    edges =
      Enum.reduce(graph.tree, edges, fn test, edges ->
        Map.update(edges, test, sources, &(&1 ++ sources))
      end)

    %Graph{
      graph
      | mode: :node,
        reach: reach,
        links: links,
        edges: Map.new(edges, fn {file, tos} -> {file, Enum.uniq(tos)} end),
        names: Map.new(reach.scans, fn {path, scan} -> {path, Reach.names(scan)} end),
        defs: Map.new(reach.mods, fn {m, mod} -> {m, mod.paths |> Map.keys() |> Enum.sort()} end)
    }
  end

  defp build_modules(%Graph{} = graph, files, sources, scanned, hashes, opts) do
    wiring = wiring(graph.root, graph.settings, opts)

    %{scans: scans} =
      found = module_edges(graph, files, sources, scanned, hashes, wiring, opts[:cache])

    %Graph{
      graph
      | edges: found.edges,
        names: Map.new(scans, fn {path, scan} -> {path, scan.refs} end),
        defs: found.defs
    }
  end

  # The links between files by the module names their text holds (`testing/FR-001`).
  defp module_edges(graph, files, sources, scanned, hashes, wiring, cache) do
    listed = MapSet.new(files)
    scans = scan_all(graph.root, scanned, hashes, cache)
    defs = group(for {path, scan} <- scans, module <- scan.defs, do: {module, path})
    impls = group(for {path, scan} <- scans, target <- scan.impl_for, do: {target, path})

    edges =
      Map.new(scans, fn {path, scan} ->
        referenced = Enum.flat_map(scan.refs, &resolve(&1, defs))

        wired =
          Enum.flat_map(scan.defs, fn module ->
            Enum.flat_map(Map.get(wiring, module, []), &resolve(&1, defs)) ++
              Map.get(impls, module, [])
          end)

        files = Enum.filter(scan.files, &MapSet.member?(listed, &1))
        {path, (referenced ++ wired ++ files) |> Enum.uniq() |> List.delete(path)}
      end)

    edges =
      Enum.reduce(graph.tree, edges, fn test, edges ->
        Map.update(edges, test, sources, &Enum.uniq(&1 ++ sources))
      end)

    %{scans: scans, defs: defs, edges: edges}
  end

  @doc "Each module the `paths` under `root` define, with the paths defining it."
  def defs(root, paths) do
    paths
    |> Task.async_stream(&{&1, parse(Path.join(root, &1)).defs},
      ordered: false,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, {path, modules}} -> Enum.map(modules, &{&1, path}) end)
    |> group()
  end

  @doc "Each of the `paths` under `root` with the module names it references."
  def names(root, paths) do
    paths
    |> Task.async_stream(&{&1, parse(Path.join(root, &1)).refs},
      ordered: false,
      timeout: :infinity
    )
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  @doc "The paths defining `parts`, or its longest defined prefix, in `defs`."
  def resolve(parts, defs) do
    parts
    |> prefixes()
    |> Enum.find_value([], &Map.get(defs, &1))
  end

  @doc "The project files under `root`: git's tracked and unignored files, else every file."
  def files(root) do
    files =
      if RawFile.exists?(Path.join(root, ".git")) do
        {out, 0} =
          System.cmd(
            RawFile.executable("git"),
            ~w(ls-files -z --cached --others --exclude-standard),
            cd: root
          )

        String.split(out, <<0>>, trim: true)
      else
        root
        |> Path.join("**")
        |> RawFile.wildcard()
        |> Enum.map(&Path.relative_to(&1, root))
      end

    files |> Enum.filter(&RawFile.regular?(Path.join(root, &1))) |> Enum.uniq() |> Enum.sort()
  end

  def closure_in(%Graph{mode: :node, reach: reach} = graph, test) do
    if test in graph.tree do
      graph.edges |> reach([test | local_globals(graph, test)]) |> with_globals(graph, test)
    else
      reach
      |> Reach.reach(node_starts(graph, test))
      |> Reach.files()
      |> with_globals(graph, test)
    end
  end

  def closure_in(%Graph{} = graph, test) do
    graph.edges
    |> reach([test | local_globals(graph, test)])
    |> MapSet.union(
      MapSet.new(graph.globals ++ local_globals(graph, test) ++ listing(graph, test))
    )
  end

  defp with_globals(files, graph, test),
    do:
      MapSet.union(
        files,
        MapSet.new(graph.globals ++ local_globals(graph, test) ++ listing(graph, test))
      )

  # The app's `mix.exs` is a leaf, its bytes in the key.
  @doc false
  def node_starts(graph, test) do
    helper = helper(graph.settings, test)
    for path <- [test | local_globals(graph, test)], path in [test, helper], do: {:source, path}
  end

  @doc """
  `%{test => closure_in(graph, test)}` for each of `tests`; over the node
  graph every closure is computed in one pass (`Reach.files_from/2`).
  """
  def closures_in(%Graph{mode: :node, reach: reach} = graph, tests) do
    {tree, walked} = Enum.split_with(tests, &(&1 in graph.tree))

    starts = Map.new(walked, &{&1, node_starts(graph, &1)})

    reach
    |> Reach.files_from(starts)
    |> Map.new(fn {test, files} -> {test, with_globals(files, graph, test)} end)
    |> Map.merge(Map.new(tree, &{&1, closure_in(graph, &1)}))
  end

  def closures_in(%Graph{} = graph, tests) do
    tests
    |> Task.async_stream(&{&1, closure_in(graph, &1)}, timeout: :infinity)
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  @doc """
  Each test's key, over the closure paths `keep` accepts. Over the node graph
  a test's key covers each node it reaches with the node's hash, and the
  bytes of its leaf files, the globals, its app's `mix.exs` and helper and
  the test file (`testing/FR-1297`); a test whose closure is the whole tree
  is keyed over its files. In either mode the key holds no `mix.lock`, but
  the dependency files and lock entries `Gatehouse.Tests.Locks.keys/2`
  names for its closure and app (`testing/FR-1501`).
  """
  def keys_in(graph, tests, keep \\ fn _path -> true end)

  def keys_in(%Graph{mode: :node} = graph, tests, keep) do
    {tree, walked} = Enum.split_with(tests, &(&1 in graph.tree))
    starts = Map.new(walked, &{&1, node_starts(graph, &1)})
    table = node_table(graph.reach, starts, keep)
    slim = for_keys(graph)

    walked
    |> spread()
    |> Task.async_stream(&node_keys(slim, table, &1, keep), timeout: :infinity)
    |> Enum.flat_map(fn {:ok, keys} -> keys end)
    |> Map.new()
    |> Map.merge(file_keys(slim, Enum.map(tree, &{&1, nil}), keep))
  end

  def keys_in(%Graph{} = graph, tests, keep),
    do: file_keys(for_keys(graph), Enum.map(tests, &{&1, nil}), keep)

  # ⚠️ Each key task gets a copy of what it is given: pass only what a key reads, never the
  # parsed sources and name tables.
  defp for_keys(%Graph{} = graph),
    do: %Graph{graph | names: %{}, defs: %{}, reach: nil, links: nil}

  defp chunk(tests), do: max(div(length(tests), System.schedulers_online()), 1)

  # Neighbours in a sorted list reach alike, so each task takes every nth test.
  defp spread(tests) do
    tests
    |> Enum.with_index(&{rem(&2, System.schedulers_online()), &1})
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.values()
  end

  # The node graph over ids. The ids follow the order of the nodes' entries in a key, so
  # sorting a test's ids sorts its entries.
  defp node_table(%Reach{scans: scans, edges: edges}, starts, keep) do
    rows =
      for({from, tos} <- edges, node <- [from | tos], uniq: true, do: node)
      |> Enum.concat(starts |> Map.values() |> Enum.concat())
      |> Enum.uniq()
      |> Enum.map(&node_row(&1, scans))
      |> Enum.sort()

    ids = rows |> Enum.with_index() |> Map.new(fn {{_entry, node}, id} -> {node, id} end)
    out = for {_entry, node} <- rows, do: edges |> Map.get(node, []) |> Enum.map(&ids[&1])

    %{
      rows: List.to_tuple(rows),
      out: List.to_tuple(out),
      starts: Map.new(starts, fn {test, nodes} -> {test, Enum.map(nodes, &ids[&1])} end),
      dropped: for(path <- Map.keys(scans), not keep.(path), into: MapSet.new(), do: path)
    }
  end

  defp node_row({path, local} = node, scans) when is_binary(path) and local != :file do
    hashes = Map.get(scans[path] || %{}, :hashes, %{})
    {node_entry(path, local, Map.get(hashes, local, "none")), node}
  end

  defp node_row(node, _scans), do: {"", node}

  defp walk_ids([], _out, seen), do: Map.keys(seen)

  defp walk_ids([id | rest], out, seen) do
    {rest, seen} =
      Enum.reduce(elem(out, id), {rest, seen}, fn
        to, acc when is_map_key(elem(acc, 1), to) -> acc
        to, {rest, seen} -> {[to | rest], Map.put(seen, to, true)}
      end)

    walk_ids(rest, out, seen)
  end

  defp node_entry(path, local, hash),
    do: IO.iodata_to_binary([?n, path, 0, inspect(local), 0, hash, ?\n])

  defp node_keys(graph, table, tests, keep) do
    parts =
      for test <- tests do
        starts = table.starts[test]

        {code, leaves} =
          starts
          |> walk_ids(table.out, Map.new(starts, &{&1, true}))
          |> Enum.sort(:desc)
          |> Enum.reduce({[], []}, fn id, {code, leaves} ->
            case elem(table.rows, id) do
              {_entry, {path, :file}} -> {code, [path | leaves]}
              {entry, {path, _local}} when is_binary(path) -> {[{path, entry} | code], leaves}
              _join -> {code, leaves}
            end
          end)

        deps =
          dep_paths(graph, test, leaves ++ Enum.dedup(Enum.map(code, &elem(&1, 0))))

        files =
          Enum.uniq(
            leaves ++
              graph.globals ++ local_globals(graph, test) ++ [test | listing(graph, test) ++ deps]
          )

        entries = for {path, entry} <- code, not MapSet.member?(table.dropped, path), do: entry
        {test, entries, Enum.filter(files, keep)}
      end

    missing =
      for {_test, _code, files} <- parts,
          path <- files,
          not is_map_key(graph.hashes, path),
          uniq: true,
          do: path

    hashes = Map.merge(graph.hashes, hash_all(missing, graph.root))

    for {test, code, files} <- parts do
      files = Enum.map(files, &[?f, &1, 0, Map.fetch!(hashes, &1), ?\n])
      entries = [Enum.sort([mode_entry(:node) | files]) | code]
      {test, :sha256 |> :crypto.hash(entries) |> Base.encode16(case: :lower)}
    end
  end

  defp file_keys(%Graph{root: root} = graph, pairs, keep) do
    pairs
    |> Enum.chunk_every(chunk(pairs))
    |> Task.async_stream(
      fn pairs ->
        closures =
          Map.new(pairs, fn {test, closure} ->
            closure = closure || closure_in(graph, test)
            deps = dep_paths(graph, test, closure)
            {test, closure |> MapSet.union(MapSet.new(deps)) |> MapSet.filter(keep)}
          end)

        missing =
          for {_test, closure} <- closures,
              path <- closure,
              not is_map_key(graph.hashes, path),
              uniq: true,
              do: path

        hashes = Map.merge(graph.hashes, hash_all(missing, root))
        Enum.map(closures, fn {test, closure} -> {test, digest(closure, hashes, graph.mode)} end)
      end,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, keys} -> keys end)
    |> Map.new()
  end

  # The mode is part of every node-mode key, so a pass recorded under one
  # mode is never read under the other (`testing/FR-1298`). A module key has
  # no mode entry and keeps the value it had before the node mode existed;
  # the entry starts with a byte no path holds, so no module key can equal it.
  defp mode_entry(:node), do: [0, "mode node", ?\n]

  defp digest(closure, hashes, mode) do
    entries = closure |> Enum.sort() |> Enum.map(&[&1, 0, Map.fetch!(hashes, &1), ?\n])

    if(mode == :node, do: [mode_entry(:node) | entries], else: entries)
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  @doc """
  `[{test, cause}]`, sorted by test: each test a change of `changed` selects,
  with one cause. `removed:` lists `{path, modules}` of deleted files. Over
  the node graph, `base:` names the ref whose blobs of the changed `.ex`
  files give the base hashes (`testing/FR-1297`): a test is selected by a
  node it reaches whose hash differs or that the base lacks, named
  `<path>: <Module>.<name>`, `<path>: @<name>` or `<path>: body`; by any
  node of a file that lost one; and by a changed file it reads. A changed
  `mix.lock` selects by the dependencies it changed, its old version read at
  `base:` (`Gatehouse.Tests.Locks`, `testing/FR-1494`).
  """
  def affected_in(graph, changed, opts \\ []) do
    {locks, changed} = graph |> relative(changed) |> Enum.split_with(&Settings.lock?/1)
    {named, selected} = Gatehouse.Tests.Locks.seeds(graph, locks, opts[:base])
    opts = Keyword.update(opts, :removed, named, &(&1 ++ named))

    (select(graph, changed, opts) ++ selected)
    |> Enum.reduce(%{}, fn {test, cause}, acc -> Map.put_new(acc, test, cause) end)
    |> Enum.sort()
  end

  defp select(%Graph{mode: :node} = graph, changed, opts) do
    changed = relative(graph, changed)
    globals = MapSet.new(graph.globals)
    {wide, files} = Enum.split_with(changed, &(MapSet.member?(globals, &1) or local_global?(&1)))

    by_rule =
      for cause <- wide,
          test <-
            if(MapSet.member?(globals, cause), do: graph.tests, else: app_tests(graph, cause)),
          do: {test, cause}

    index = nodes_by_file(graph.reach)

    removed =
      for {path, files} <- removed_seeds(graph, opts),
          file <- files,
          seed <- wide_seeds(index, file, path),
          do: seed

    seeds = Enum.flat_map(files, &node_seeds(graph, index, &1, opts[:base])) ++ removed

    # A function names a cause closer than its file does.
    seeds = Enum.sort_by(seeds, fn {{_, local}, cause} -> {local == :file, cause} end)
    labels = graph.reach.edges |> reverse() |> labeled(seeds)

    by_node =
      for test <- graph.tests,
          label = labels[{:source, test}] || labels[{:source, helper(graph.settings, test)}],
          do: {test, label}

    sources = MapSet.new(Map.keys(graph.reach.scans))
    scanned = Enum.filter(files, &MapSet.member?(sources, &1))
    by_tree = for test <- graph.tree, scanned != [], do: {test, hd(scanned)}

    (by_rule ++ by_node ++ by_tree ++ by_listing(graph, opts))
    |> Enum.reduce(%{}, fn {test, cause}, acc -> Map.put_new(acc, test, cause) end)
    |> Enum.sort()
  end

  defp select(%Graph{} = graph, changed, opts) do
    globals = MapSet.new(graph.globals)
    reverse = reverse(graph.edges)

    seeds = Enum.map(relative(graph, changed), &{&1, [&1]}) ++ removed_seeds(graph, opts)

    seeds
    |> Enum.sort()
    |> Enum.reduce(%{}, fn {cause, starts}, acc ->
      selected =
        cond do
          MapSet.member?(globals, cause) ->
            graph.tests

          local_global?(cause) ->
            app_tests(graph, cause)

          true ->
            reached = reach(reverse, starts)

            Enum.filter(graph.tests, fn test ->
              MapSet.member?(reached, test) or
                MapSet.member?(reached, helper(graph.settings, test))
            end)
        end

      Enum.reduce(selected, acc, &Map.put_new(&2, &1, cause))
    end)
    |> Map.merge(Map.new(by_listing(graph, opts)), fn _test, cause, _listing -> cause end)
    |> Enum.sort()
  end

  # `testing/FR-1624`: each tree walker, when `listing:` names a source or
  # test file the diff added or removed (a rename is both).
  defp by_listing(graph, opts) do
    case for(
           path <- relative(graph, Keyword.get(opts, :listing, [])),
           listed?(graph, path),
           do: path
         ) do
      [] -> []
      [path | _] -> for test <- graph.walkers, do: {test, "added or removed: " <> path}
    end
  end

  defp listed?(graph, path),
    do: Settings.source?(graph.settings, path) or Settings.test?(graph.settings, path)

  # A tagged test, and one with a line that lists the tree, walks it.
  defp tree_and_walkers(root, settings, tests) do
    Enum.reduce(Enum.reverse(tests), {[], []}, fn test, {tree, walkers} ->
      source = RawFile.read!(Path.join(root, test))

      cond do
        Regex.match?(settings.tree, source) -> {[test | tree], [test | walkers]}
        settings.walk && Regex.match?(settings.walk, source) -> {tree, [test | walkers]}
        true -> {tree, walkers}
      end
    end)
  end

  defp listing(graph, test), do: if(test in graph.walkers, do: [@listing_entry], else: [])

  defp listing_digest(paths) do
    paths
    |> Enum.sort()
    |> Enum.intersperse(<<0>>)
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  defp relative(graph, changed),
    do: changed |> Enum.map(&Path.relative_to(&1, graph.root)) |> Enum.uniq() |> Enum.sort()

  defp app_tests(graph, cause), do: Enum.filter(graph.tests, &(cause in local_globals(graph, &1)))

  defp removed_seeds(graph, opts) do
    for {path, modules} <- Keyword.get(opts, :removed, []) do
      {path,
       for({file, names} <- graph.names, Enum.any?(names, &removed?(&1, modules)), do: file)}
    end
  end

  defp node_seeds(graph, index, path, base) do
    scan = graph.reach.scans[path]

    cond do
      Reach.unparsed?(graph.reach, path) ->
        wide_seeds(index, path, "unparsed: " <> path)

      base == nil or scan == nil or Path.extname(path) != ".ex" ->
        wide_seeds(index, path, path)

      true ->
        case base_hashes(graph.root, base, path) do
          :unparsed ->
            wide_seeds(index, path, path)

          before ->
            case Enum.sort(Map.keys(before) -- Map.keys(scan.hashes)) do
              [lost | _] ->
                wide_seeds(index, path, node_cause(path, lost))

              [] ->
                [{{path, :file}, path}] ++
                  for {local, hash} <- scan.hashes,
                      before[local] != hash,
                      do: {{path, local}, node_cause(path, local)}
            end
        end
    end
  end

  defp wide_seeds(index, path, cause),
    do: for(node <- [{path, :file} | Map.get(index, path, [])], do: {node, cause})

  defp base_hashes(root, base, path) do
    case System.cmd(RawFile.executable("git"), ["show", "#{base}:#{path}"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {source, 0} ->
        case Reach.parse(source, path) do
          %{unparsed: true} -> :unparsed
          scan -> scan.hashes
        end

      _new ->
        %{}
    end
  end

  @doc "How `--explain` names the node `local` of `path` (`testing/FR-1297`)."
  def node_cause(path, {:fun, m, name}), do: "#{path}: #{Enum.join(m, ".")}.#{name}"
  def node_cause(path, {:attr, _m, name}), do: "#{path}: @#{name}"
  def node_cause(path, {:docs, _m}), do: "#{path}: @doc"
  def node_cause(path, _body_or_top), do: "#{path}: body"

  @doc "Every node the test files of the node graph not tagged `closure: :tree` reach."
  def reached(%Graph{mode: :node, reach: reach} = graph) do
    tree = MapSet.new(graph.tree)

    starts =
      for test <- graph.tests,
          not MapSet.member?(tree, test),
          start <- node_starts(graph, test),
          uniq: true,
          do: start

    Reach.reach(reach, starts)
  end

  @doc """
  The test files the node selection picks when only the node `{path, local}`
  changes, as `affected_in/3` does: every test file when `path` is a
  global; else those whose reach holds the node or the file read as data,
  and every test tagged `closure: :tree`.
  """
  def node_selection(%Graph{mode: :node} = graph, {path, _local} = node) do
    if path in graph.globals do
      Enum.sort(graph.tests)
    else
      labels = graph.reach.edges |> reverse() |> labeled([{node, path}, {{path, :file}, path}])

      walked =
        for test <- graph.tests,
            labels[{:source, test}] || labels[{:source, helper(graph.settings, test)}],
            do: test

      Enum.sort(Enum.uniq(walked ++ graph.tree))
    end
  end

  defp nodes_by_file(reach) do
    for {node, tos} <- reach.edges, n <- [node | tos], file <- Reach.file_of(n), reduce: %{} do
      acc -> Map.update(acc, file, MapSet.new([n]), &MapSet.put(&1, n))
    end
    |> Map.new(fn {file, nodes} -> {file, MapSet.to_list(nodes)} end)
  end

  defp labeled(reverse, seeds) do
    seen = Enum.reduce(seeds, %{}, fn {node, cause}, seen -> Map.put_new(seen, node, cause) end)
    walk_labels(reverse, seeds, seen)
  end

  defp walk_labels(_reverse, [], seen), do: seen

  defp walk_labels(reverse, [{node, cause} | rest], seen) do
    next = reverse |> Map.get(node, []) |> Enum.uniq() |> Enum.reject(&is_map_key(seen, &1))
    seen = Enum.reduce(next, seen, &Map.put(&2, &1, cause))
    walk_labels(reverse, Enum.map(next, &{&1, cause}) ++ rest, seen)
  end

  def unpassed_in(%Graph{} = graph, store, tests \\ nil) do
    Unrecorded.carry(graph, store)

    graph
    |> keys_in(tests || graph.tests)
    |> Enum.reject(fn {_test, key} -> Gatehouse.Tests.Store.passed?(store, key) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  @doc "The module names a source defines, for a file no longer in the tree."
  def defined(source) do
    case Code.string_to_quoted(source, emit_warnings: false) do
      {:ok, ast} ->
        ast
        |> walk(%{module: nil, aliases: %{}, scope: []}, empty())
        |> elem(1)
        |> Map.fetch!(:defs)

      _ ->
        []
    end
  end

  defp removed?(name, modules) do
    Enum.any?(modules, &(name == &1 or List.starts_with?(name, &1)))
  end

  defp local_global?(path), do: Path.basename(path) in ["mix.exs", "test_helper.exs"]

  defp helper(settings, test),
    do: Settings.in_app(Settings.app_dir(settings, test), "test/test_helper.exs")

  defp local_globals(%Graph{root: root, settings: settings}, test) do
    app = Settings.app_dir(settings, test)

    for path <- [Settings.in_app(app, "mix.exs"), Settings.in_app(app, "test/test_helper.exs")],
        RawFile.regular?(Path.join(root, path)),
        do: path
  end

  defp reach(edges, starts) do
    do_reach(edges, starts, MapSet.new(starts))
  end

  defp do_reach(_edges, [], seen), do: seen

  defp do_reach(edges, [path | rest], seen) do
    next = edges |> Map.get(path, []) |> Enum.reject(&MapSet.member?(seen, &1))
    do_reach(edges, next ++ rest, Enum.reduce(next, seen, &MapSet.put(&2, &1)))
  end

  defp reverse(edges) do
    for {from, tos} <- edges, to <- tos, reduce: %{} do
      acc -> Map.update(acc, to, [from], &[from | &1])
    end
  end

  defp hash_all(paths, root) do
    paths
    |> Task.async_stream(
      fn path ->
        digest =
          case RawFile.read(Path.join(root, path)) do
            {:ok, body} -> :crypto.hash(:sha256, body) |> Base.encode16(case: :lower)
            {:error, _} -> "missing"
          end

        {path, digest}
      end,
      ordered: false,
      timeout: :infinity
    )
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  defp group(pairs) do
    pairs
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {key, values} -> {key, values |> Enum.uniq() |> Enum.sort()} end)
  end

  defp prefixes([_] = parts), do: [parts]

  defp prefixes(parts) do
    for length <- length(parts)..2//-1, do: Enum.take(parts, length)
  end

  defp wiring(root, settings, opts) do
    case Keyword.fetch(opts, :ports) do
      {:ok, ports} -> Map.new(ports, fn {port, impl} -> {split(port), [split(impl)]} end)
      :error -> configured_wiring(root, settings.ports)
    end
  end

  defp configured_wiring(_root, nil), do: %{}

  defp configured_wiring(root, ports) do
    ports_file = Path.join(root, ports)
    config_file = Path.join(root, "config/config.exs")

    if RawFile.regular?(ports_file) and RawFile.regular?(config_file) do
      {ports, _binding} = Code.eval_file(ports_file)
      config = Config.Reader.read!(config_file, env: :test, target: :host)

      port_edges =
        for {port, app, path} <- ports, impl = get_in(config, [app | path]), is_atom(impl) do
          {split(port), [split(impl)]}
        end

      cut = MapSet.new(ports, fn {_port, app, path} -> [app | path] end)

      config_edges =
        for {app, entries} <- config,
            {key, value} <- entries,
            module?(key),
            modules = value |> without_ports([app, key], cut) |> modules_in(),
            modules != [] do
          {split(key), Enum.map(modules, &split/1)}
        end

      (port_edges ++ config_edges)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Map.new(fn {key, lists} -> {key, lists |> Enum.concat() |> Enum.uniq()} end)
    else
      %{}
    end
  end

  defp without_ports(value, prefix, cut) when is_list(value) do
    if Keyword.keyword?(value) do
      for {key, sub} <- value, not MapSet.member?(cut, prefix ++ [key]), do: {key, sub}
    else
      value
    end
  end

  defp without_ports(value, _prefix, _cut), do: value

  defp modules_in(value) when is_atom(value), do: if(module?(value), do: [value], else: [])
  defp modules_in(value) when is_list(value), do: Enum.flat_map(value, &modules_in/1)
  defp modules_in(value) when is_tuple(value), do: value |> Tuple.to_list() |> modules_in()

  defp modules_in(value) when is_map(value) and not is_struct(value),
    do: value |> Map.to_list() |> modules_in()

  defp modules_in(_value), do: []

  defp module?(atom) when is_atom(atom), do: String.starts_with?(Atom.to_string(atom), "Elixir.")
  defp module?(_), do: false

  defp split(module), do: module |> Module.split() |> Enum.map(&String.to_atom/1)

  defp scan_all(root, paths, hashes, cache) do
    cached = read_cache(cache)

    {hits, misses} =
      paths
      |> Enum.map(&{&1, Map.fetch!(hashes, &1)})
      |> Enum.split_with(fn {_path, hash} -> is_map_key(cached, {@scan, hash}) end)

    parsed =
      misses
      |> Task.async_stream(fn {path, hash} -> {path, hash, parse(Path.join(root, path))} end,
        ordered: false,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, scan} -> scan end)

    scans =
      Enum.map(hits, fn {path, hash} -> {path, hash, Map.fetch!(cached, {@scan, hash})} end) ++
        parsed

    write_cache(cache, Map.new(scans, fn {_path, hash, raw} -> {{@scan, hash}, raw} end), cached)
    Map.new(scans, fn {path, _hash, raw} -> {path, resolve_files(root, path, raw)} end)
  end

  defp reach_all(root, paths, hashes, cache) do
    cached = read_cache(cache)

    {hits, misses} =
      paths
      |> Enum.map(&{&1, Map.fetch!(hashes, &1)})
      |> Enum.split_with(fn {_path, hash} -> is_map_key(cached, {:reach, @reach_scan, hash}) end)

    parsed =
      misses
      |> Task.async_stream(
        fn {path, hash} ->
          {path, hash, Reach.parse(RawFile.read!(Path.join(root, path)), path)}
        end,
        ordered: false,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, scan} -> scan end)

    scans =
      Enum.map(hits, fn {path, hash} ->
        {path, hash, %{Map.fetch!(cached, {:reach, @reach_scan, hash}) | path: path}}
      end) ++ parsed

    fresh = Map.new(parsed, fn {_path, hash, scan} -> {{:reach, @reach_scan, hash}, scan} end)
    write_cache(cache, Map.merge(cached, fresh), cached)
    Map.new(scans, fn {path, _hash, scan} -> {path, scan} end)
  end

  defp read_cache(nil), do: %{}

  defp read_cache(cache) do
    case RawFile.read(cache) do
      {:ok, binary} -> :erlang.binary_to_term(binary)
      {:error, _} -> %{}
    end
  rescue
    ArgumentError -> %{}
  end

  defp write_cache(nil, _scans, _cached), do: :ok
  defp write_cache(_cache, scans, scans), do: :ok

  defp write_cache(cache, scans, _cached),
    do: Gatehouse.AtomicFile.write!(cache, :erlang.term_to_binary(scans))

  # `%{hash => %{defs:, refs:, embeds:, strings:}}` for each `{hash, read}` of
  # `items`, `read` giving the source; kept by hash in `cache` `<> ".deps"`,
  # for `Gatehouse.Tests.Locks.keys/2`.
  @doc false
  def source_scans(items, cache) do
    cache = cache && cache <> ".deps"
    cached = read_cache(cache)

    {hits, misses} =
      Enum.split_with(items, fn {hash, _read} -> is_map_key(cached, {@dep_scan, hash}) end)

    scans =
      misses
      |> Task.async_stream(
        fn {hash, read} ->
          {{@dep_scan, hash},
           read.() |> parse_source() |> Map.take([:defs, :refs, :embeds, :strings])}
        end,
        ordered: false,
        timeout: :infinity
      )
      |> Map.new(fn {:ok, pair} -> pair end)
      |> Map.merge(
        Map.new(hits, fn {hash, _read} -> {{@dep_scan, hash}, cached[{@dep_scan, hash}]} end)
      )

    write_cache(cache, scans, cached)
    Map.new(scans, fn {{@dep_scan, hash}, scan} -> {hash, scan} end)
  end

  defp parse(full) do
    case RawFile.read(full) do
      {:ok, source} -> parse_source(source)
      _ -> empty()
    end
  end

  defp parse_source(source) do
    case Code.string_to_quoted(source, emit_warnings: false) do
      {:ok, ast} ->
        {_env, acc} = walk(ast, %{module: nil, aliases: %{}, scope: []}, empty())

        acc
        |> Map.new(fn {field, values} -> {field, Enum.uniq(values)} end)
        |> Map.put(:guards, guards(source))

      _ ->
        empty()
    end
  end

  defp resolve_files(root, path, raw) do
    root = Path.expand(root)
    full = Path.join(root, path)
    dir = Path.dirname(full)

    files =
      Enum.flat_map(raw.strings, fn literal ->
        [Path.expand(literal, dir), Path.expand(literal, root)]
        |> Enum.map(&regular_files(&1, root))
        |> Enum.find([], &(&1 != []))
      end) ++
        Enum.flat_map(raw.embeds, &RawFile.wildcard(Path.join(dir, &1 <> ".heex"))) ++
        Enum.filter([Path.rootname(full) <> ".html.heex"], &RawFile.regular?/1) ++
        Enum.flat_map(Map.get(raw, :guards, []), &guarded_files(root, &1, dir))

    files =
      files
      |> Enum.map(&Path.relative_to(&1, root))
      |> Enum.reject(&String.starts_with?(&1, ["/", ".."]))
      |> Enum.uniq()

    %{defs: raw.defs, refs: raw.refs, impl_for: raw.impl_for, files: files}
  end

  # A `# guards: PATH` line naming one project file or directory, relative to the file's
  # directory or any directory above it up to the root, is an edge to the files under it:
  # a test that reads a directory by a path it builds still selects on an edit there.
  @doc false
  def guards(source) do
    for [_, path] <- Regex.scan(~r/^\s*# guards: (\S+\/\S*)\s*$/m, source), do: path
  end

  @doc false
  def guarded_files(root, guard, dir) do
    dir
    |> Stream.iterate(&Path.dirname/1)
    |> Enum.take_while(&(&1 == root or String.starts_with?(&1, root <> "/")))
    |> Enum.map(&Path.expand(guard, &1))
    |> Enum.find_value([], fn full ->
      cond do
        RawFile.regular?(full) ->
          [full]

        RawFile.dir?(full) ->
          full |> Path.join("**") |> wildcard() |> Enum.filter(&RawFile.regular?/1)

        true ->
          nil
      end
    end)
  end

  defp regular_files(full, root) do
    cond do
      String.contains?(full, "*") ->
        full |> wildcard() |> Enum.filter(&RawFile.regular?/1)

      config_dir?(full, root) ->
        full |> Path.join("**") |> wildcard() |> Enum.filter(&RawFile.regular?/1)

      true ->
        Enum.filter([full], &RawFile.regular?/1)
    end
  end

  # Only a directory under a `config` directory of the project stands for its
  # files (`testing/FR-1592`): any other directory a literal names is no edge.
  defp config_dir?(full, root) do
    rel = Path.relative_to(full, root)

    not String.starts_with?(rel, ["/", ".."]) and "config" in Path.split(rel) and
      RawFile.dir?(full)
  end

  defp wildcard(pattern) do
    RawFile.wildcard(pattern)
  rescue
    ErlangError -> []
  end

  defp empty, do: %{defs: [], refs: [], impl_for: [], strings: [], embeds: [], guards: []}

  defp add(acc, field, value), do: Map.update!(acc, field, &[value | &1])

  defp walk({:__block__, _, exprs}, env, acc) when is_list(exprs) do
    Enum.reduce(exprs, {env, acc}, fn expr, {env, acc} -> walk(expr, env, acc) end)
  end

  defp walk({kind, _, [{:__aliases__, _, raw} | _] = args}, env, acc)
       when kind in [:defmodule, :defprotocol] do
    module = nested_name(raw, env)
    body = args |> Enum.drop(1) |> Enum.filter(&is_list/1) |> Enum.concat()
    outer = nest_alias(raw, env)
    inner = %{outer | module: module}
    {_inner, acc} = walk(body, inner, add(acc, :defs, module))
    {outer, acc}
  end

  defp walk({:defimpl, _, [protocol | rest]}, env, acc) do
    keywords = rest |> Enum.filter(&is_list/1) |> Enum.concat()
    protocol_name = expand_ast(protocol, env)

    targets =
      case Keyword.fetch(keywords, :for) do
        {:ok, list} when is_list(list) -> Enum.map(list, &expand_ast(&1, env))
        {:ok, one} -> [expand_ast(one, env)]
        :error -> [env.module]
      end
      |> Enum.reject(&is_nil/1)

    acc =
      if protocol_name, do: add(acc, :refs, protocol_name), else: acc

    acc =
      Enum.reduce(targets, acc, fn target, acc ->
        acc = add(acc, :impl_for, target)

        if protocol_name,
          do: add(acc, :defs, protocol_name ++ target),
          else: acc
      end)

    {_env, acc} = walk(Keyword.drop(keywords, [:for]), env, acc)
    {env, acc}
  end

  defp walk({directive, _, [{{:., _, [base, :{}]}, _, suffixes} | _]}, env, acc)
       when directive in [:alias, :require] do
    case expand_ast(base, env) do
      nil ->
        {env, acc}

      base ->
        Enum.reduce(suffixes, {env, acc}, fn
          {:__aliases__, _, parts}, {env, acc} when is_list(parts) ->
            full = base ++ parts
            {put_alias(env, List.last(parts), full), add(acc, :refs, full)}

          _other, state ->
            state
        end)
    end
  end

  defp walk({directive, _, [target | rest]}, env, acc) when directive in [:alias, :require] do
    case expand_ast(target, env) do
      nil ->
        walk_children([target | rest], env, acc)

      full ->
        acc = add(acc, :refs, full)

        case rest do
          [opts] when is_list(opts) ->
            case Keyword.get(opts, :as) do
              {:__aliases__, _, [name]} -> {put_alias(env, name, full), acc}
              _ when directive == :alias -> {put_alias(env, List.last(full), full), acc}
              _ -> {env, acc}
            end

          [] when directive == :alias ->
            {put_alias(env, List.last(full), full), acc}

          _ ->
            {env, acc}
        end
    end
  end

  defp walk({:embed_templates, _, [pattern | _]} = node, env, acc) when is_binary(pattern) do
    {_env, acc} = walk_children(elem(node, 2), env, add(acc, :embeds, pattern))
    {env, acc}
  end

  defp walk({{:., _, [{:__aliases__, _, [:Module]}, :concat]}, _, args}, env, acc) do
    parts =
      case args do
        [list] when is_list(list) -> concat_parts(list, env)
        [{:sigil_w, _, _} = sigil] -> concat_parts([sigil], env)
        many -> concat_parts(many, env)
      end

    acc = if parts == [], do: acc, else: add(acc, :refs, parts)
    walk_children(args, env, acc)
  end

  defp walk({:scope, _, [_ | _] = args}, env, acc) do
    case Enum.split(args, -1) do
      {head, [[do: body]]} ->
        {_env, acc} = walk_children(head, env, acc)
        {_inner, acc} = walk(body, %{env | scope: scope_alias(head, env)}, acc)
        {env, acc}

      _ ->
        walk_children(args, env, acc)
    end
  end

  defp walk({:__aliases__, _, _} = node, env, acc) do
    case expand_ast(node, env) do
      nil -> {env, acc}
      full when env.scope == [] -> {env, add(acc, :refs, full)}
      full -> {env, acc |> add(:refs, full) |> add(:refs, env.scope ++ full)}
    end
  end

  defp walk({form, _, args}, env, acc) do
    {_env, acc} = walk(form, env, acc)
    {_env, acc} = walk_children(args, env, acc)
    {env, acc}
  end

  defp walk({left, right}, env, acc) do
    {_env, acc} = walk(left, env, acc)
    {_env, acc} = walk(right, env, acc)
    {env, acc}
  end

  defp walk(list, env, acc) when is_list(list), do: walk_children(list, env, acc)

  defp walk(atom, env, acc) when is_atom(atom) do
    case Atom.to_string(atom) do
      "Elixir." <> name ->
        {env, add(acc, :refs, name |> String.split(".") |> Enum.map(&String.to_atom/1))}

      _ ->
        {env, acc}
    end
  end

  defp walk(binary, env, acc) when is_binary(binary) do
    if path_literal?(binary) or Reach.dir_literal?(binary),
      do: {env, add(acc, :strings, binary)},
      else: {env, acc}
  end

  defp walk(_other, env, acc), do: {env, acc}

  defp path_literal?(binary) do
    byte_size(binary) < 200 and Path.extname(binary) != "" and
      not String.contains?(binary, ["\n", " ", "://", "**"]) and
      (String.contains?(binary, "/") or
         (String.ends_with?(binary, [".ex", ".exs"]) and not String.contains?(binary, "*")))
  end

  defp walk_children(args, env, acc) when is_list(args) do
    acc = Enum.reduce(args, acc, fn arg, acc -> arg |> walk(env, acc) |> elem(1) end)
    {env, acc}
  end

  defp walk_children(_args, env, acc), do: {env, acc}

  defp scope_alias(args, env) do
    Enum.reduce(args, env.scope, fn
      {:__aliases__, _, _} = ast, scope -> scope ++ (expand_ast(ast, env) || [])
      opts, scope when is_list(opts) -> scope_option(Keyword.get(opts, :alias), scope, env)
      _arg, scope -> scope
    end)
  end

  defp scope_option(nil, scope, _env), do: scope
  defp scope_option(false, _scope, _env), do: []
  defp scope_option(ast, scope, env), do: scope ++ (expand_ast(ast, env) || [])

  defp put_alias(env, name, full), do: %{env | aliases: Map.put(env.aliases, name, full)}

  defp nested_name([head | rest] = raw, env) do
    cond do
      not is_atom(head) -> expand_ast({:__aliases__, [], raw}, env) || []
      Map.has_key?(env.aliases, head) -> env.aliases[head] ++ rest
      env.module -> env.module ++ raw
      true -> raw
    end
  end

  defp nest_alias([head | _], %{module: module} = env)
       when is_atom(head) and not is_nil(module) do
    if Map.has_key?(env.aliases, head), do: env, else: put_alias(env, head, module ++ [head])
  end

  defp nest_alias(_raw, env), do: env

  defp expand_ast({:__aliases__, _, [{:__MODULE__, _, _} | rest]}, %{module: module})
       when is_list(module),
       do: module ++ rest

  defp expand_ast({:__aliases__, _, [head | rest] = parts}, env) when is_atom(head) do
    if Enum.all?(rest, &is_atom/1) do
      case Map.fetch(env.aliases, head) do
        {:ok, full} -> full ++ rest
        :error -> parts
      end
    end
  end

  defp expand_ast({:__MODULE__, _, _}, %{module: module}) when is_list(module), do: module

  defp expand_ast(atom, _env) when is_atom(atom) and not is_nil(atom) do
    case Atom.to_string(atom) do
      "Elixir." <> name -> name |> String.split(".") |> Enum.map(&String.to_atom/1)
      _ -> nil
    end
  end

  defp expand_ast(_ast, _env), do: nil

  defp concat_parts(items, env) do
    items
    |> Enum.reduce_while([], fn item, parts ->
      case concat_item(item, env) do
        nil -> {:halt, parts}
        more -> {:cont, parts ++ more}
      end
    end)
  end

  defp concat_item({:sigil_w, _, [{:<<>>, _, [words]}, _]}, _env) when is_binary(words),
    do: words |> String.split() |> Enum.map(&String.to_atom/1)

  defp concat_item(binary, _env) when is_binary(binary),
    do:
      binary |> String.trim_leading("Elixir.") |> String.split(".") |> Enum.map(&String.to_atom/1)

  defp concat_item(atom, env) when is_atom(atom) and not is_nil(atom) and not is_boolean(atom) do
    expand_ast(atom, env) || [atom]
  end

  defp concat_item(ast, env), do: expand_ast(ast, env)
end
