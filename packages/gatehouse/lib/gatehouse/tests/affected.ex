defmodule Gatehouse.Tests.Affected do
  @moduledoc """
  The selection behind `mix gatehouse.affected` and `mix gatehouse.lanes
  --full`.

  With `--since REF`: every test file whose closure holds a file changed
  between `REF` and the working tree. With `--since-base`: the same from the
  fork, the commit where HEAD left the resolved base (`testing/FR-1374`),
  after the line `base: BASE (fork SHA)`; when there is no fork, the line
  `base: BASE, no fork: REASON` and every test file, each with the cause
  `no fork` (`testing/FR-1375`). The two flags together are a usage error.
  Without either: every test file whose key has no recorded pass or
  whole-file skip; with either and `--unpassed`, that selection less the
  files with such a record (`testing/FR-1532`). A diff also narrows the
  derived tests of a selected file to the declarations it touched
  (`testing/FR-1271`). `--explain` prints each cause, and over the node graph
  the links to it with their sources (`testing/FR-12203`). Before it selects,
  the passes of the read-only shared store `GATEHOUSE_SHARED_PASSES` (or
  `shared:`) join the local one, and an unreachable one is said in one line
  (`testing/FR-2079`).
  """
  @moduledoc tier: :public

  alias Gatehouse.CodeLinks
  alias Gatehouse.Config
  alias Gatehouse.Tests.Closure, as: TestClosure
  alias Gatehouse.Tests.Derived
  alias Gatehouse.Tests.Risk
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.Store
  alias Gatehouse.Tests.Unrecorded

  @switches [
    since: :string,
    since_base: :boolean,
    explain: :boolean,
    dry_run: :boolean,
    prune: :boolean,
    part: :string,
    unpassed: :boolean,
    files: :string
  ]
  @prune_days 30
  @snapshot {__MODULE__, :snapshot}

  @doc """
  `:none`, or `{:run, selection}` with the selected `tests`, the
  `machine_global` ones among them and the `run` file the recorder reads.
  `opts`: `graph:` the graph to select from (else `graph/2`), `store:` the
  pass store, `links:` as in `Gatehouse.CodeLinks.graph/2`.
  """
  def select(root, args, opts \\ []) do
    {flags, _rest} = OptionParser.parse!(args, strict: @switches)

    if flags[:since] && flags[:since_base],
      do: Mix.raise("--since and --since-base each name the diff; pass one")

    store = opts[:store] || Store.default(root)

    if flags[:prune] do
      steady = Store.beside(store, "steady")
      Mix.shell().info("Pruned #{Store.prune(store, @prune_days)} recorded passes")
      Mix.shell().info("Pruned #{Store.prune(steady, @prune_days)} recorded steady files")

      Mix.shell().info(
        "Pruned #{Store.prune(Store.skipped_dir(store), @prune_days)} recorded skips"
      )

      steps = Store.beside(store, "steps")
      Mix.shell().info("Pruned #{Store.prune(steps, @prune_days)} recorded step keys")

      links = CodeLinks.dir(store)
      Mix.shell().info("Pruned #{Store.prune(links, @prune_days)} recorded code links")

      Store.prune(Unrecorded.dir(store), @prune_days)
    end

    if args == ["--prune"] do
      :none
    else
      share(
        store,
        Keyword.get_lazy(opts, :shared, fn -> Config.env("GATEHOUSE_SHARED_PASSES") end)
      )

      chosen(opts[:graph] || graph(root, store), store, flags)
    end
  end

  # testing/FR-2079: the shared passes join the local store before a selection reads it.
  defp share(_store, source) when source in [nil, ""], do: :ok

  defp share(store, source) do
    case Store.merge_shared(store, source) do
      {:ok, merged} ->
        Mix.shell().info("shared passes: #{merged} merged from #{source}")

      {:unreachable, why} ->
        Mix.shell().info("shared passes unreachable, selecting on the local store: #{why}")
    end
  end

  defp chosen(graph, store, opts) do
    opts = based(graph, opts)
    narrowed = narrow(graph, opts)
    {graph, {chosen, dropped}} = choose_recorded(graph, store, opts, narrowed.suites)
    chosen = in_part(graph, chosen, opts[:part])
    dropped = dropped && in_part(graph, dropped, opts[:part])
    tests = Enum.map(chosen, &elem(&1, 0))

    Mix.shell().info(
      "#{length(tests)} of #{length(graph.tests)} test files selected#{dropped(dropped)}"
    )

    if !opts[:dry_run], do: record_selection(graph.root, length(tests), length(graph.tests))

    if opts[:explain] || opts[:dry_run] do
      chains = if opts[:explain], do: chains(graph, chosen), else: %{}

      Enum.each(chosen, fn {test, cause} ->
        Mix.shell().info(if opts[:explain], do: "  #{test}  <- #{cause}", else: "  #{test}")
        for link <- Map.get(chains, test, []), do: Mix.shell().info("    #{link}")
      end)
    end

    if opts[:explain] do
      Enum.each(dropped || [], fn {test, why} -> Mix.shell().info("  #{test}: #{why}") end)
    end

    if narrowed.skip != [],
      do:
        Mix.shell().info(
          "derived tests of #{length(narrowed.skip)} declarations the diff does not touch are left out"
        )

    if opts[:dry_run] || tests == [],
      do: :none,
      else: {:run, selection(graph, store, tests, narrowed.skip)}
  end

  defp chains(%{mode: :node} = graph, [_ | _] = chosen),
    do: CodeLinks.Graph.chains(graph.links, graph, chosen)

  defp chains(_graph, _chosen), do: %{}

  # testing/FR-1594: each selection of a gate run appends `N/M` to the worktree's
  # selection file, which a precommit clears when it starts; the parts of one
  # run add up.
  @doc false
  def record_selection(root, selected, total) do
    with path when is_binary(path) <- selection_path(root),
         :ok <- File.mkdir_p(Path.dirname(path)) do
      File.write(path, "#{selected}/#{total}\n", [:append])
    end
  end

  @doc false
  # The worktree's own selection file, nil outside git.
  def selection_path(root) do
    case System.cmd("git", ~w(rev-parse --path-format=absolute --git-path gatehouse-selection),
           cd: root,
           stderr_to_stdout: true
         ) do
      {path, 0} -> String.trim(path)
      _ -> nil
    end
  end

  @doc false
  # `"N/M"` over the selections noted since `clear_selection/1`: their files
  # summed over all the test files; nil when none was noted.
  def selected(root) do
    with path when is_binary(path) <- selection_path(root),
         {:ok, text} <- File.read(path),
         [_ | _] = rows <- text |> String.split() |> Enum.flat_map(&parse_share/1) do
      {ns, ms} = Enum.unzip(rows)
      "#{Enum.sum(ns)}/#{Enum.max(ms)}"
    else
      _ -> nil
    end
  end

  @doc false
  # testing/FR-1594: of the precommits' `N/M` selections, how many there are and
  # how many selected every test file.
  def whole_share(selections) do
    rows = Enum.flat_map(selections, &parse_share/1)
    %{precommits: length(rows), whole: Enum.count(rows, fn {n, m} -> n == m end)}
  end

  @doc false
  def share_line(%{precommits: 0}), do: "whole selections 0 of 0 precommits (-)"

  def share_line(%{precommits: n, whole: w}),
    do: "whole selections #{w} of #{n} precommits (#{round(w * 100 / n)}%)"

  defp parse_share(row) when not is_binary(row), do: []

  defp parse_share(row) do
    with [n, m] <- String.split(row, "/"),
         {n, ""} <- Integer.parse(n),
         {m, ""} <- Integer.parse(m) do
      [{n, m}]
    else
      _ -> []
    end
  end

  @doc false
  def clear_selection(root) do
    if path = selection_path(root), do: File.rm(path)
    :ok
  end

  defp in_part(_graph, chosen, nil), do: chosen

  defp in_part(graph, chosen, part) do
    names = Enum.map(graph.settings.parts, &Atom.to_string(elem(&1, 0)))

    if part not in names,
      do: Mix.raise("--part is one of #{Enum.join(names, ", ")}, got #{inspect(part)}")

    kept = graph |> part(Enum.map(chosen, &elem(&1, 0)), String.to_atom(part)) |> MapSet.new()
    Enum.filter(chosen, &MapSet.member?(kept, elem(&1, 0)))
  end

  defp dropped(nil), do: ""

  defp dropped(dropped) do
    passes = Enum.count(dropped, &(elem(&1, 1) == "recorded pass"))
    skips = length(dropped) - passes
    skips = if skips > 0, do: ", #{skips} with a recorded skip", else: ""
    " (#{passes} with a recorded pass#{skips})"
  end

  @doc """
  `tests` of `graph` in the part `name` of `tests: [parts:]`: a part listing
  app directories holds their tests that do not share the machine; the part
  given `:rest` holds every test no listed part holds.
  """
  def part(graph, tests, name) do
    case Keyword.fetch!(graph.settings.parts, name) do
      :rest -> Enum.reject(tests, &listed?(graph, &1))
      dirs -> Enum.filter(tests, &in_part?(graph, &1, dirs))
    end
  end

  defp listed?(graph, test) do
    Enum.any?(graph.settings.parts, fn {_name, dirs} ->
      dirs != :rest and in_part?(graph, test, dirs)
    end)
  end

  defp in_part?(graph, test, dirs) do
    Settings.app_dir(graph.settings, test) in dirs and
      not TestClosure.shares_the_machine?(graph, test)
  end

  @doc """
  `[{lane, files}]`: each base lane's selected files, relative to its app.
  The `serial` lane takes only `selection.machine_global`, and no lane takes
  a file in `held`, which its tier lane runs.
  """
  def lane_files(lanes, selection, held, serial) do
    for {name, app_dir, _args, _env} <- lanes do
      files =
        for test <- selection.tests,
            in_dir?(test, app_dir),
            not is_map_key(held, test),
            name != serial or MapSet.member?(selection.machine_global, test),
            do: Path.relative_to(test, app_dir)

      {name, files}
    end
  end

  @doc "Whether `test` lies under the lane directory `dir`, `\"\"` being the project itself."
  def in_dir?(_test, ""), do: true
  def in_dir?(test, dir), do: String.starts_with?(test, dir <> "/")

  @doc "The key a lane's wall time is recorded under: its app and the test files its `args` name."
  def lane_key(app_dir, args) do
    files = args |> Enum.filter(&String.ends_with?(&1, ".exs")) |> Enum.sort()
    digest = :crypto.hash(:sha256, Enum.intersperse([app_dir | files], 0))
    "lane:" <> Base.encode16(digest, case: :lower)
  end

  @doc """
  The lanes of `predicted`, `[{ms, lane}]`, longest first, each at its wall
  time in `recorded` (`%{lane_key => ms}`) when its file set ran before.
  """
  def longest_first(predicted, recorded) do
    predicted
    |> Enum.sort_by(fn {ms, {_name, app_dir, args, _env}} ->
      -Map.get(recorded, lane_key(app_dir, args), ms)
    end)
    |> Enum.map(&elem(&1, 1))
  end

  @doc "Every test file, with the recorder on: the full run's selection."
  def full(root) do
    store = Store.default(root)
    graph = graph(root, store)
    selection(graph, store, graph.tests)
  end

  @doc """
  The graph of `root` built now, kept as the one `graph/2` returns for `root`
  in this VM: every step of a gate selects and records under the keys of the
  tree it started on.
  """
  def snapshot(root, store, opts \\ []) do
    graph = TestClosure.build(Path.expand(root), Keyword.merge(building(store), opts))
    :persistent_term.put(@snapshot, graph)
    graph
  end

  @doc """
  Runs `run` inside a snapshot of `root`'s graph and drops, with a warning,
  every pass recorded during it whose key has moved since.
  """
  def around(gate, root, run) do
    store = Store.default(root)
    started = System.os_time(:second)
    graph = snapshot(root, store)
    results = run.()

    # A selection that loaded test files left the graph it chose by.
    graphs = Enum.uniq([graph, :persistent_term.get(@snapshot)])

    case Enum.flat_map(graphs, &moved(&1, store, started)) do
      [] ->
        :ok

      moved ->
        Mix.shell().info([
          :yellow,
          "changed during #{gate}, passes not kept:\n  " <> Enum.join(moved, "\n  ")
        ])
    end

    results
  end

  @doc "The kept snapshot of `root`, else its graph built now."
  def graph(root, store) do
    root = Path.expand(root)

    case :persistent_term.get(@snapshot, nil) do
      %TestClosure.Graph{root: ^root} = graph -> graph
      _ -> TestClosure.build(root, building(store))
    end
  end

  # No step of a gate has compiled yet when it selects, so a node graph compiles what changed.
  defp building(store), do: [cache: cache(store), store: store, compile: true]

  @doc """
  The tests whose pass was recorded in `store` under `graph`'s key at or
  after `since` (POSIX seconds) and whose key has moved since; their passes
  are dropped. A record written since, as the run of a test file writes one,
  moves no key.
  """
  def moved(graph, store, since, opts \\ []) do
    recorded =
      for {test, key} <- TestClosure.keys_in(graph, graph.tests),
          {:ok, %File.Stat{mtime: mtime}} <- [File.stat(Path.join(store, key), time: :posix)],
          mtime >= since,
          do: {test, key}

    without = if graph.links, do: MapSet.to_list(graph.links.unrecorded), else: []
    defaults = [cache: cache(store), store: store, mode: graph.mode, without: without]
    now = TestClosure.build(graph.root, Keyword.merge(defaults, opts))

    present = MapSet.new(now.tests)
    current = TestClosure.keys_in(now, for({test, _} <- recorded, test in present, do: test))

    moved = for {test, key} <- recorded, current[test] != key, do: {test, key}
    Enum.each(moved, fn {_test, key} -> File.rm(Path.join(store, key)) end)
    moved |> Enum.map(&elem(&1, 0)) |> Enum.sort()
  end

  @doc "The closure misses the recorder wrote during a run."
  def misses(%{run: run}) do
    %{misses: dir} = run |> File.read!() |> :erlang.binary_to_term()

    case File.ls(dir) do
      {:ok, files} ->
        files
        |> Enum.flat_map(&(dir |> Path.join(&1) |> File.read!() |> String.split()))
        |> Enum.uniq()

      {:error, _} ->
        []
    end
  end

  @doc """
  The line a full run prints for each closure miss, naming the mode the
  stale pass was keyed under (`testing/FR-1298`).
  """
  def miss_lines(%{run: run} = selection) do
    mode = run |> File.read!() |> :erlang.binary_to_term() |> Map.get(:mode, :module)

    for file <- misses(selection),
        do: "closure miss: #{file} failed under a #{mode} key that had passed"
  end

  # `testing/FR-1271`: the declarations the diff leaves alone, and the suites a kit change reruns.
  defp narrow(graph, opts) do
    if ref = opts[:since],
      do: Derived.narrow(graph, changed(graph.root, ref)),
      else: %{skip: [], suites: []}
  end

  # `testing/FR-1374`: the diff from where HEAD left the resolved base, so
  # commits the base gained after the fork select nothing. No fork selects
  # every test (`testing/FR-1375`).
  defp based(graph, opts) do
    if opts[:since_base] && !opts[:files] do
      base = Gatehouse.Base.ref(graph.root)

      case Gatehouse.Base.fork(graph.root, base) do
        {:ok, fork} ->
          Mix.shell().info("base: #{base} (fork #{fork})")
          Keyword.put(opts, :since, fork)

        {:error, reason} ->
          Mix.shell().info("base: #{base}, no fork: #{reason}")
          opts
      end
    else
      opts
    end
  end

  # `testing/FR-12278`: a test file with no compiler record is chosen by all its
  # modules reach. Loading it for its record costs less than running it, and
  # that many spared runs pay for the second graph.
  @load_from 50
  defp choose_recorded(graph, store, opts, suites) do
    choice = choose(graph, store, opts, suites)
    {wide, spared} = if opts[:files], do: {[], 0}, else: widened(graph, choice)

    if spared < @load_from do
      {graph, choice}
    else
      Mix.shell().info("loading #{length(wide)} test files that have no compiler record")
      CodeLinks.load(graph, wide, store)
      graph = TestClosure.build(graph.root, Keyword.delete(graph.opts, :compile))
      if :persistent_term.get(@snapshot, nil), do: :persistent_term.put(@snapshot, graph)
      {graph, choose(graph, store, opts, suites)}
    end
  end

  # The test files to load and how many of them a record would spare: of an
  # app's others, the share that its recorded test files were left out in.
  defp widened(%{links: %{unrecorded: unrecorded}} = graph, {chosen, dropped}) do
    app = &Settings.app_dir(graph.settings, &1)
    picked = MapSet.new(chosen ++ (dropped || []), &elem(&1, 0))

    recorded =
      graph.tests |> Enum.reject(&MapSet.member?(unrecorded, &1)) |> Enum.group_by(app)

    # A changed test file, and every test after a changed global, runs with a record too.
    wide =
      for {test, cause} <- chosen,
          MapSet.member?(unrecorded, test),
          cause != test and cause not in graph.globals,
          do: test

    for {dir, files} <- Enum.group_by(wide, app),
        share = left_out(recorded[dir], picked),
        share > 0,
        reduce: {[], 0} do
      {load, spared} -> {files ++ load, spared + share * length(files)}
    end
  end

  defp widened(_graph, _choice), do: {[], 0}

  defp left_out(nil, _picked), do: 1
  defp left_out(tests, picked), do: Enum.count(tests, &(&1 not in picked)) / length(tests)

  defp choose(graph, store, opts, suites) do
    case opts[:files] do
      nil ->
        choose_unnamed(graph, store, opts, suites)

      files ->
        names = String.split(files, ",")
        {for(test <- graph.tests, test in names, do: {test, "named by --files"}), nil}
    end
  end

  defp choose_unnamed(graph, store, opts, suites) do
    case {opts[:since], opts[:since_base]} do
      {nil, true} ->
        graph.tests
        |> Enum.map(&{&1, "no fork"})
        |> with_suites(suites)
        |> unpassed(graph, store, opts[:unpassed])

      {nil, _} ->
        skipped = skipped(graph, store, graph.tests)

        chosen =
          graph
          |> TestClosure.unpassed_in(
            store,
            Enum.reject(graph.tests, &MapSet.member?(skipped, &1))
          )
          |> Enum.map(&{&1, "no recorded pass"})

        {chosen, nil}

      {ref, _} ->
        graph |> since(ref) |> with_suites(suites) |> unpassed(graph, store, opts[:unpassed])
    end
  end

  defp with_suites(chosen, suites) do
    taken = MapSet.new(chosen, &elem(&1, 0))
    Enum.sort(chosen ++ for(test <- suites, test not in taken, do: {test, "a kit's source"}))
  end

  defp skipped(graph, store, tests) do
    Unrecorded.carry(graph, store)

    for {test, key} <- TestClosure.keys_in(graph, tests),
        Store.skipped?(store, key),
        into: MapSet.new(),
        do: test
  end

  # `testing/FR-1532`: `{kept, dropped}`, each dropped file with the record
  # that dropped it.
  defp unpassed(chosen, _graph, _store, flag) when flag != true, do: {chosen, nil}

  defp unpassed(chosen, graph, store, true) do
    tests = Enum.map(chosen, &elem(&1, 0))
    unpassed = graph |> TestClosure.unpassed_in(store, tests) |> MapSet.new()
    skipped = skipped(graph, store, tests)

    Enum.reduce(Enum.reverse(chosen), {[], []}, fn {test, _cause} = pick, {kept, dropped} ->
      cond do
        not MapSet.member?(unpassed, test) -> {kept, [{test, "recorded pass"} | dropped]}
        MapSet.member?(skipped, test) -> {kept, [{test, "recorded skip"} | dropped]}
        true -> {[pick | kept], dropped}
      end
    end)
  end

  @doc "`[{test, cause}]`: every test of `graph` whose closure holds a file changed since `ref`, or one `ref` held that is now gone."
  def since(graph, ref) do
    root = graph.root

    untracked = git(root, ~w(ls-files --others --exclude-standard))
    changed = changed(root, ref)

    # `testing/FR-1624`: the paths a tree walker's listing gains or loses.
    listing =
      git(root, ["diff", "--name-only", "--no-renames", "--diff-filter=AD", ref]) ++ untracked

    removed =
      for path <- git(root, ["diff", "--name-only", "--no-renames", "--diff-filter=D", ref]),
          Path.extname(path) in [".ex", ".exs"],
          {source, 0} =
            System.cmd("git", ["show", "#{ref}:#{path}"], cd: root, stderr_to_stdout: true),
          modules = TestClosure.defined(source),
          modules != [],
          do: {path, modules}

    TestClosure.affected_in(graph, changed, removed: removed, base: ref, listing: listing)
  end

  defp changed(root, ref) do
    git(root, ["diff", "--name-only", "--no-renames", ref]) ++
      git(root, ~w(ls-files --others --exclude-standard))
  end

  defp git(root, args) do
    {out, 0} = System.cmd("git", args, cd: root)
    String.split(out, "\n", trim: true)
  end

  @doc """
  `files` split into `count` lanes, `[{predicted_ms, files}]`, longest
  processing time first: each file, longest first, goes to the lane with the
  least predicted time. A file with no entry in `durations` counts as their
  median.
  """
  def balanced(files, durations, count) do
    median = median(Map.values(durations))

    files
    |> Enum.map(&{Map.get(durations, &1, median), &1})
    |> Enum.sort_by(fn {ms, file} -> {-ms, file} end)
    |> Enum.reduce(Map.new(1..count, &{&1, {0, []}}), fn {ms, file}, lanes ->
      {index, _} = Enum.min_by(lanes, fn {index, {total, _}} -> {total, index} end)
      Map.update!(lanes, index, fn {total, files} -> {total + ms, [file | files]} end)
    end)
    |> Enum.sort()
    |> Enum.map(fn {_index, {total, files}} -> {total, Enum.sort(files)} end)
  end

  @doc """
  `durations` with each async file in `files` (read under `root`) at its time
  over `cases`, the `--max-cases` its lane runs with.
  """
  def async_weighted(durations, files, root, cases) do
    for file <- files,
        ms = durations[file],
        Regex.match?(~r/\basync:\s*true\b/, File.read!(Path.join(root, file))),
        into: durations,
        do: {file, div(ms, cases)}
  end

  defp median([]), do: 1000

  defp median(values) do
    sorted = Enum.sort(values)
    Enum.at(sorted, div(length(sorted), 2))
  end

  @doc "The scan cache beside `store`."
  def cache(store), do: Store.beside(store, "scans.etf")

  @doc """
  The selection of `tests` with the run file the recorder reads, and each
  test's rank (`Gatehouse.Tests.Risk.ranks/4`), in the run file by absolute
  path so a lane built from it can be ordered.
  """
  def selection(graph, store, tests, derived_skip \\ []) do
    keys = TestClosure.keys_in(graph, tests)
    Unrecorded.note(graph, store)
    ranks = Risk.ranks(graph, Risk.changed(graph.root), store, tests)
    prefix = store |> Store.beside("run") |> Path.basename()

    dir =
      Gatehouse.TempPath.path(prefix)

    File.mkdir_p!(dir)
    run = Path.join(dir, "run.etf")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: graph.root,
        store: store,
        misses: Path.join(dir, "misses"),
        mode: graph.mode,
        keys: Map.new(keys, fn {test, key} -> {Path.join(graph.root, test), key} end),
        ranks: Map.new(ranks, fn {test, rank} -> {Path.join(graph.root, test), rank} end),
        derived_skip: derived_skip
      })
    )

    %{
      tests: tests,
      machine_global:
        tests |> Enum.filter(&TestClosure.machine_global?(graph, &1)) |> MapSet.new(),
      run: run,
      ranks: ranks
    }
  end
end
