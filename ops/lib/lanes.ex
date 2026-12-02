defmodule Ops.Lanes do
  @moduledoc """
  Lagrange's lane table for `Gatehouse.Tests.Lanes` (`testing/FR-064`): one
  lane per package with a test helper and one for `ops`, and the contract,
  tier and live sets.

  `LAGRANGE_TEST_LANES`, `LAGRANGE_TEST_CASES` and `LAGRANGE_TEST_PARTITIONS`
  pin the lanes at once, their cases and a split lane's partitions; unset,
  `Gatehouse.Budget` sizes them from the machine (`testing/FR-901`).
  """
  @behaviour Gatehouse.Tests.Lanes.Table

  alias Gatehouse.Tests.{Affected, Closure, Store}

  @root Path.expand("../..", __DIR__)

  @impl true
  def base_lanes do
    env = lane_env()

    Enum.flat_map(test_dirs(), fn
      "packages/" <> name = dir ->
        [{name, dir, [], [{"MIX_DEPS_PATH", deps()} | env]}]

      "ops" = dir ->
        [{"ops", dir, [], env}]
    end)
  end

  @impl true
  def split(_name), do: :single

  @impl true
  def prepare(lanes, _dir) do
    prepare_deps(@root)
    seed_builds(@root, for({_, "packages/" <> _ = dir, _, _} <- lanes, uniq: true, do: dir))
    Gatehouse.StaleDependents.mark(@root)
    seed_template(@root)
    LagrangeTestKit.Lanes.preflight(lanes, env: &suite_env/1)
  end

  @doc """
  Brings a linked worktree's `deps/` to its `mix.lock` once per lock
  (`testing/FR-1045`): clones each dependency directory the worktree lacks
  from the main checkout, copy-on-write where the disk has it, then runs
  `mix deps.get` in the gates' env, which fetches what is missing and
  replaces what does not match the lock. It writes the stamp of
  `testing/FR-1003` and skips all of it while the stamp matches and `deps/`
  is a directory of the worktree's own. A `deps/` that links elsewhere is
  replaced by the worktree's own first, so its fetch reaches no other
  checkout. A failed `mix deps.get` raises, naming `root` and Mix's output.
  The main checkout is left to its own session hook.
  """
  def prepare_deps(root, mix \\ "mix", env \\ []) do
    stamp = Path.join(root, "_build/gatehouse_prepared")
    want = lock_stamp(root)
    deps = Path.join(root, "deps")

    with main when main != nil <- main_checkout(root),
         false <- own_dir?(deps) and File.read(stamp) == {:ok, want} do
      unless own_dir?(deps), do: File.rm(deps)
      clone_missing_deps(Path.join(main, "deps"), deps)

      case System.cmd(mix, ["deps.get"],
             cd: root,
             env: deps_get_env() ++ env,
             stderr_to_stdout: true
           ) do
        {_, 0} ->
          File.mkdir_p!(Path.dirname(stamp))
          File.write!(stamp, want)

        {output, _} ->
          tail = output |> String.split("\n") |> Enum.take(-20) |> Enum.join("\n")

          Mix.raise(
            "could not bring #{root}'s deps/ to its mix.lock: `mix deps.get` failed:\n" <> tail
          )
      end
    end

    :ok
  end

  @doc """
  Seeds `dir`'s template build path, `_build/template`, with each finished
  Hex dependency build of the package's own `_build/test` that its `config/`
  does not configure, under `seed_builds/2`'s rules, so the first template
  build compiles none of them again (`testing/FR-1042`). The test build is
  only read.
  """
  def seed_template(root, dir \\ "packages/lagrange_kernel") do
    package = Path.join(root, dir)
    from = Path.join(package, "_build/test/lib")
    lib = Path.join(package, "_build/template/lib")
    configured = configured(package)

    if File.dir?(from) do
      for {dep, :hex} <- graph(package, root, project_reader([package])),
          dep not in configured,
          source = Path.join(from, dep),
          File.exists?(Path.join([source, "ebin", dep <> ".app"])),
          target = Path.join(lib, dep),
          not File.exists?(target) do
        File.mkdir_p!(lib)
        clone(source, target)
      end
    end

    :ok
  end

  # The hook's stamp: the lock's sha256 and the env the gates compile in.
  defp lock_stamp(root) do
    lock =
      case File.read(Path.join(root, "mix.lock")),
        do: (
          {:ok, text} -> text
          _ -> ""
        )

    Base.encode16(:crypto.hash(:sha256, lock), case: :lower) <> " test\n"
  end

  defp own_dir?(path), do: match?({:ok, %File.Stat{type: :directory}}, File.lstat(path))

  defp clone_missing_deps(from, to) do
    with {:ok, deps} <- File.ls(from) do
      File.mkdir_p!(to)

      for dep <- deps,
          File.dir?(Path.join(from, dep)),
          not File.exists?(Path.join(to, dep)),
          do: clone(Path.join(from, dep), Path.join(to, dep))
    end
  end

  # The worktree's own deps/, lock and build, whatever the calling lane set.
  defp deps_get_env do
    [{"MIX_ENV", "test"}] ++
      for name <- ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
          do: {name, nil}
  end

  @doc """
  Seeds each of `dirs`' missing test build of a Hex dependency in its test
  graph from a sibling package's, else from the main checkout's when `root`
  is a linked worktree, by copy-on-write clone where the disk has it, so the
  packages and worktrees compile each shared dependency once. A source counts
  only when it is finished, holding the `.app` a build writes last, and its
  graph holds the same optional dependencies of that dependency, which its
  build compiled against. A copy lands whole or not at all, and a package left
  without one compiles its own. A dependency a package's
  `config/` configures, and a path dependency, is never seeded: a path
  dependency's optional modules follow the package that built it.

  A build Mix compiled before one of those optional dependencies joined the
  graph is no source, and a package's own such build is dropped, so Mix
  compiles it again: Mix itself keeps it, and a solver crux chose at compile
  time stays missing.
  """
  def seed_builds(root, dirs) do
    optional = optional_deps(root)
    main_dirs = main_dirs(root)

    read =
      [root | Enum.map(main_dirs, &elem(&1, 1))]
      |> Enum.uniq()
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "packages/*")))
      |> Enum.concat(Enum.map(dirs, &Path.join(root, &1)))
      |> project_reader()

    targets = Map.new(dirs, &{&1, graph(Path.join(root, &1), root, read)})

    main = for {dir, checkout} <- main_dirs, do: {dir, graph(dir, checkout, read)}

    sources =
      for {dir, graph} <-
            Enum.map(targets, fn {dir, graph} -> {Path.join(root, dir), graph} end) ++ main,
          lib = Path.join(dir, "_build/test/lib"),
          {:ok, deps} <- [File.ls(lib)],
          dep <- deps,
          graph[dep] == :hex,
          File.exists?(Path.join([lib, dep, "ebin", dep <> ".app"])),
          held = held(optional, dep, graph),
          saw?(Path.join(lib, dep), held),
          reduce: %{} do
        acc -> Map.put_new(acc, {dep, held}, Path.join(lib, dep))
      end

    for {dir, graph} <- targets,
        lib = Path.join([root, dir, "_build/test/lib"]),
        configured = configured(Path.join(root, dir)),
        {dep, :hex} <- graph do
      held = held(optional, dep, graph)
      target = Path.join(lib, dep)
      unless saw?(target, held), do: drop(target)
      source = dep not in configured && sources[{dep, held}]

      if source && not File.exists?(target) do
        File.mkdir_p!(lib)
        clone(source, target)
      end
    end

    :ok
  end

  # Whether the build compiled beside each of `held`, as its Mix manifest
  # records in the lock it compiled with; a build with no readable manifest counts.
  defp saw?(build, held) do
    with {:ok, binary} <- File.read(Path.join(build, ".mix/compile.elixir")),
         manifest when is_tuple(manifest) <- :erlang.binary_to_term(binary),
         %{lock: lock} <- Enum.find(Tuple.to_list(manifest), &match?(%{lock: _}, &1)) do
      held -- Enum.map(lock, &to_string(elem(&1, 0))) == []
    else
      _unreadable -> true
    end
  rescue
    ArgumentError -> true
  end

  defp drop(build) do
    trash =
      Path.join(
        Path.dirname(build),
        "../.stale-#{System.pid()}-#{System.unique_integer([:positive])}-#{Path.basename(build)}"
      )

    if File.rename(build, trash) == :ok, do: File.rm_rf!(trash)
  end

  defp optional_deps(root), do: lock_deps(root, & &1[:optional])

  defp lock_deps(root, keep?) do
    for {app, entry} <- Mix.Dep.Lock.read(Path.join(root, "mix.lock")),
        is_tuple(entry) and tuple_size(entry) > 5,
        into: %{} do
      {to_string(app), for({dep, _req, opts} <- elem(entry, 5), keep?.(opts), do: to_string(dep))}
    end
  end

  defp held(optional, dep, graph),
    do: Enum.filter(Map.get(optional, dep, []), &Map.has_key?(graph, &1))

  defp graph(dir, root, read) do
    required = lock_deps(root, &(!&1[:optional]))
    test? = &(&1[:only] == nil or :test in List.wrap(&1[:only]))
    walk(Enum.map(project_deps(read, dir, test?), &{&1, dir}), required, read, %{})
  end

  defp walk([], _required, _read, graph), do: graph

  defp walk([{{name, opts}, base} | rest], required, read, graph) do
    name = to_string(name)

    cond do
      Map.has_key?(graph, name) ->
        walk(rest, required, read, graph)

      path = opts[:path] ->
        dir = Path.expand(path, base)
        children = project_deps(read, dir, &(&1[:only] == nil and !&1[:optional]))
        walk(Enum.map(children, &{&1, dir}) ++ rest, required, read, Map.put(graph, name, :path))

      true ->
        children = for dep <- Map.get(required, name, []), do: {{dep, []}, base}
        walk(children ++ rest, required, read, Map.put(graph, name, :hex))
    end
  end

  defp project_deps(read, dir, keep?),
    do: Enum.filter(read.(dir), fn {_, opts} -> keep?.(opts) end)

  defp project_reader(dirs) do
    known = read_projects(dirs)

    fn dir ->
      dir = Path.expand(dir)
      Map.get_lazy(known, dir, fn -> Map.fetch!(read_projects([dir]), dir) end)
    end
  end

  @read_projects """
  Mix.start()
  Mix.env(:test)

  normalize = fn
    {name, opts} when is_list(opts) -> {name, opts}
    {name, _req} -> {name, []}
    {name, _req, opts} -> {name, opts}
  end

  for dir <- System.argv(), into: %{} do
    deps =
      if File.regular?(Path.join(dir, "mix.exs")) do
        Mix.Project.in_project(String.to_atom(Path.basename(dir)), dir, fn _ ->
          for dep <- Mix.Project.config()[:deps] || [],
              {name, opts} = normalize.(dep),
              do: {name, Keyword.take(opts, [:only, :optional, :path])}
        end)
      else
        []
      end

    {dir, deps}
  end
  |> :erlang.term_to_binary()
  |> Base.encode64()
  |> then(&IO.write("\n" <> &1))
  """

  defp read_projects(dirs) do
    dirs = dirs |> Enum.map(&Path.expand/1) |> Enum.uniq()
    {output, 0} = System.cmd("elixir", ["-e", @read_projects | dirs])
    output |> String.split("\n") |> List.last() |> Base.decode64!() |> :erlang.binary_to_term()
  end

  defp main_dirs(root) do
    case main_checkout(root) do
      nil ->
        []

      main ->
        for dir <- Path.wildcard(Path.join(main, "packages/*")),
            File.dir?(Path.join(dir, "_build/test/lib")),
            do: {dir, main}
    end
  end

  # The main checkout when `root` is the top of a linked worktree, else nil.
  defp main_checkout(root) do
    with {out, 0} <-
           System.cmd("git", ["rev-parse", "--show-toplevel", "--git-common-dir"],
             cd: root,
             stderr_to_stdout: true
           ),
         [top, common] <- String.split(out, "\n", trim: true),
         true <- physical(top) == physical(root),
         main = Path.dirname(Path.expand(common, root)),
         true <- physical(main) != physical(root) do
      main
    else
      _ -> nil
    end
  end

  defp physical(dir) do
    case System.cmd("pwd", ["-P"], cd: dir) do
      {out, 0} -> String.trim(out)
      _ -> dir
    end
  end

  defp configured(dir) do
    for file <- Path.wildcard(Path.join(dir, "config/*.exs")),
        [_, app] <- Regex.scan(~r/^\s*config\s+:(\w+)/m, File.read!(file)),
        uniq: true,
        do: app
  end

  defp clone(source, target) do
    partial =
      Path.join(
        Path.dirname(target),
        "../.seeding-#{System.pid()}-#{System.unique_integer([:positive])}-#{Path.basename(target)}"
      )

    with :ok <- copy(source, partial), do: File.rename(partial, target)
    File.rm_rf!(partial)
  end

  defp copy(source, target) do
    case System.cmd("cp", ["-c", "-R", source, target], stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      _ ->
        File.rm_rf!(target)
        with {:ok, _} <- File.cp_r(source, target), do: :ok
    end
  end

  # Test files compile as strictly as `lib` (`testing/FR-1025`).
  @impl true
  def compiled(_own_build), do: ["--warnings-as-errors"]

  @impl true
  def held(root, tests), do: LagrangeTestKit.Lanes.held(root, tests)

  @impl true
  def held_tags do
    LagrangeTestKit.Lanes.tiers([]) |> Enum.map(&to_string(elem(&1, 0))) |> Enum.uniq()
  end

  @impl true
  def gate_lanes(_args), do: contract_lanes([]) ++ due_tiers(&LagrangeTestKit.Lanes.gate/1)

  @impl true
  def named_lanes("contracts", changes), do: contract_lanes(changes)
  def named_lanes("tiers", _args), do: due_tiers()

  def named_lanes("live", _args),
    do: Enum.map(LagrangeTestKit.Lanes.live(&suite_env/1), &elem(&1, 1))

  @impl true
  def at_once, do: env_count("LAGRANGE_TEST_LANES")

  @impl true
  def partitions, do: env_count("LAGRANGE_TEST_PARTITIONS")

  @impl true
  def cases, do: env_count("LAGRANGE_TEST_CASES")

  # The gate runs from the root project, which loads the test kit; `ops`
  # compiled on its own does not depend on it, and never calls this.
  @compile {:no_warn_undefined, LagrangeTestKit.Database}
  @impl true
  def db_connections, do: LagrangeTestKit.Database.max_connections()

  @impl true
  def suite_env("packages/" <> _), do: [{"MIX_DEPS_PATH", deps()} | lane_env()]
  def suite_env(_suite), do: lane_env()

  @doc """
  A lane per package the graders' `contract.yaml` scenarios name, `ops` for a
  grader no scenario names. `changes` narrows the run to those change ids;
  with none, a draft's graders and a contract's fixtures stay out.
  """
  def contract_lanes(changes) do
    apps = contract_apps()

    @root
    |> Path.join("openspec/changes/*/contract/**/*_test.exs")
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, @root))
    |> Enum.reject(&String.contains?(&1, "/contract/fixtures/"))
    |> Enum.filter(fn path ->
      change = Enum.at(Path.split(path), 2)
      if changes == [], do: not draft?(change), else: change in changes
    end)
    |> Enum.group_by(&Map.get(apps, &1, "ops"))
    |> Enum.sort()
    |> Enum.map(fn {app, files} ->
      {dir, up} = if app == "ops", do: {"ops", "../"}, else: {"packages/" <> app, "../../"}

      {"contracts-" <> app, dir, ["--exclude", "pending" | Enum.map(files, &(up <> &1))],
       suite_env(dir)}
    end)
  end

  @doc """
  The tier lanes of `lanes` (default the `mix test.tiers` ones) with a tagged
  file no pass is recorded for in the tier's own store.
  """
  def due_tiers(lanes \\ &LagrangeTestKit.Lanes.tiers/1) do
    if :os.type() != {:unix, :linux} do
      Mix.shell().info(
        "linux_bind_mount: not run, this host is not Linux and its Docker VM remaps uids across a bind mount"
      )
    end

    lanes = lanes.(&suite_env/1)
    off = LagrangeTestKit.Lanes.off(lanes |> Enum.map(&elem(&1, 0)) |> Enum.uniq())

    for tag <- off, do: Mix.shell().info("#{tag}: not run, its probe answers no on this machine")

    # The graph reads the whole tree; lanes whose probes all answer no need none of it.
    case for({tag, _lane} = row <- lanes, tag not in off, do: row) do
      [] -> []
      lanes -> due_tiers(lanes, Store.default(@root))
    end
  end

  defp due_tiers(lanes, store) do
    graph = Affected.graph(@root, store)

    due =
      for {tag, {_, dir, _, _} = lane} <- lanes,
          inputs = LagrangeTestKit.Lanes.inputs(tag, dir),
          due <- due_tier(lane, inputs, graph, store),
          item <- by_scenario(due, inputs),
          do: {tag, item}

    # testing/FR-1076: a broken Docker VM drops the due Docker lanes before the first starts.
    for {_tag, item} <- Gatehouse.DockerHealth.keep(due), do: item
  end

  defp by_scenario(lane, {:scenario, _fallback}), do: scenario_items(lane, @root)
  defp by_scenario(lane, _inputs), do: [lane]

  @doc """
  A due tier lane split into items by the Molecule scenarios its files name
  (`testing/FR-1246`, design D7): files that share a scenario in one item,
  files that share none in separate ones, and the files that name no
  scenario by a literal together in one item of their own. Each item's env
  names its scenarios in `GATEHOUSE_TIER_SCENARIOS` (`*` for the files with
  no literal name), which the lane pool reads for its cost and its Docker
  turns. A lane of one item keeps its name; items of more get a partition
  handed out as they start, so they run side by side.
  """
  def scenario_items({name, dir, ["--only", tag | files], env}, root) when files != [] do
    groups =
      Enum.reduce(files, [], fn file, groups ->
        case scenarios(File.read!(Path.join([root, dir, file]))) do
          names when names in [nil, []] ->
            {other, rest} = Enum.split_with(groups, &(elem(&1, 0) == :other))
            rest ++ [{:other, Enum.flat_map(other, &elem(&1, 1)) ++ [file]}]

          names ->
            set = MapSet.new(names)

            {touching, rest} =
              Enum.split_with(groups, fn {held, _files} ->
                held != :other and not MapSet.disjoint?(held, set)
              end)

            merged =
              Enum.reduce(touching, {set, []}, fn {held, held_files}, {acc, acc_files} ->
                {MapSet.union(acc, held), acc_files ++ held_files}
              end)

            rest ++ [{elem(merged, 0), elem(merged, 1) ++ [file]}]
        end
      end)
      |> Enum.map(fn {names, group} -> {names, Enum.filter(files, &(&1 in group))} end)
      |> Enum.sort_by(fn {names, _} ->
        if names == :other, do: {1, []}, else: {0, Enum.sort(names)}
      end)

    case groups do
      [{names, _files}] ->
        [{name, dir, ["--only", tag | files], [scenario_env(names) | env]}]

      groups ->
        for {names, group} <- groups do
          suffix = if names == :other, do: "other", else: names |> Enum.sort() |> Enum.join("+")

          {"#{name}-#{suffix}", dir, ["--only", tag | group],
           [{"MIX_TEST_PARTITION", Gatehouse.Tests.Risk.pooled()}, scenario_env(names) | env]}
        end
    end
  end

  def scenario_items(lane, _root), do: [lane]

  defp scenario_env(:other), do: {"GATEHOUSE_TIER_SCENARIOS", "*"}

  defp scenario_env(names),
    do: {"GATEHOUSE_TIER_SCENARIOS", names |> Enum.sort() |> Enum.join(" ")}

  @doc """
  `lane` as it runs now: none when every tagged file's key holds a pass in the
  tier's store beside `passes`, else the lane over the files that do not. A
  key covers the file's closure in `graph` and the files `inputs` matches;
  with `:all`, every tagged file runs (`testing/FR-1041`). With
  `{:scenario, fallback}`, a file that names Molecule scenarios by literal
  keys over those scenarios' inputs, and any other file over `fallback`
  (`testing/FR-1072`).
  """
  def due_tier({name, dir, ["--only", tag], env}, inputs, graph, passes) do
    store = Path.join([Path.dirname(passes), "lagrange-test-tiers", tag])

    files =
      for test <- graph.tests,
          Closure.app_dir(test, graph.settings) == dir,
          LagrangeTestKit.Lanes.tagged?(File.read!(Path.join(graph.root, test)), tag),
          do: test

    due =
      for {globs, group} <- Enum.group_by(files, &file_inputs(&1, inputs, graph.root)),
          group_due = due_in(with_inputs(graph, globs), globs, store, group),
          group_due != [],
          do: {globs, group_due}

    case due do
      [] ->
        Mix.shell().info("#{name}: #{length(files)} tagged files, every one recorded passing")
        []

      due ->
        tests = due |> Enum.flat_map(&elem(&1, 1)) |> Enum.sort()
        run = due |> Enum.map(&selection_run(&1, graph, store)) |> merge_runs()
        args = ["--only", tag | Enum.map(tests, &Path.relative_to(&1, dir))]
        [{name, dir, args, [{"GATEHOUSE_TEST_PASSES", run} | env]}]
    end
  end

  def due_tier(lane, _inputs, _graph, _store), do: [lane]

  defp due_in(_graph, :all, _store, group), do: group
  defp due_in(graph, _globs, store, group), do: Closure.unpassed_in(graph, store, group)

  defp selection_run({globs, group}, graph, store),
    do: Affected.selection(with_inputs(graph, globs), store, group).run

  # One run file for the lane: the keys and ranks of each group's run file, which share the store.
  defp merge_runs([run]), do: run

  defp merge_runs([first | _] = runs) do
    merged =
      runs
      |> Enum.map(&(&1 |> File.read!() |> :erlang.binary_to_term()))
      |> Enum.reduce(fn run, acc ->
        %{acc | keys: Map.merge(acc.keys, run.keys), ranks: Map.merge(acc.ranks, run.ranks)}
      end)

    File.write!(first, :erlang.term_to_binary(merged))
    first
  end

  # The globs a tagged file keys over: its tier's, or for `{:scenario, fallback}` its scenarios'.
  defp file_inputs(_test, {:scenario, fallback}, _root) when fallback == :all, do: :all
  defp file_inputs(test, {:scenario, fallback}, root), do: scenario_inputs(test, fallback, root)
  defp file_inputs(_test, inputs, _root), do: inputs

  defp scenario_inputs(test, fallback, root) do
    names = scenarios(File.read!(Path.join(root, test)))
    inputs = for name <- names || [], do: LagrangeHost.Molecule.inputs(root, name)

    if names in [nil, []] or :error in inputs,
      do: fallback,
      else: inputs |> Enum.flat_map(&elem(&1, 1)) |> Enum.uniq() |> Enum.sort()
  end

  defp with_inputs(graph, :all), do: graph

  defp with_inputs(graph, globs) do
    regex = Gatehouse.Glob.to_regex(globs)
    inputs = Enum.filter(Closure.files(graph.root), &Regex.match?(regex, &1))
    %{graph | globals: Enum.uniq(graph.globals ++ inputs)}
  end

  defp draft?(change) do
    case File.read(Path.join([@root, "openspec/changes", change, ".openspec.yaml"])) do
      {:ok, yaml} -> yaml =~ ~r/^status:\s*draft\s*$/m
      _ -> false
    end
  end

  defp contract_apps do
    for yaml <- Path.wildcard(Path.join(@root, "openspec/changes/*/contract.yaml")),
        scenario <- yaml |> File.read!() |> String.split(~r/^\s*- /m),
        [_, test] <- [Regex.run(~r/^\s*test:\s*(\S+)/m, scenario)],
        [_, app] <- [Regex.run(~r/^\s*app:\s*(\w+)/m, scenario)],
        into: %{},
        do: {Path.relative_to(Path.join(Path.dirname(yaml), test), @root), app}
  end

  defp test_dirs do
    ["packages/*/test/test_helper.exs", "ops/test/test_helper.exs"]
    |> Enum.flat_map(&Path.wildcard(Path.join(@root, &1)))
    |> Enum.map(&(&1 |> Path.dirname() |> Path.dirname() |> Path.relative_to(@root)))
    |> Enum.sort()
  end

  defp deps, do: Path.join(@root, "deps")

  defp lane_env, do: [{"MIX_ENV", "test"} | dash_sh()]

  defp dash_sh do
    case Enum.find(["/bin/dash", System.find_executable("dash")], &(&1 && File.regular?(&1))) do
      nil ->
        []

      dash ->
        dir = Path.join(@root, "_build/dash-sh")
        File.mkdir_p!(dir)
        File.ln_s(dash, Path.join(dir, "sh"))
        [{"PATH", dir <> ":" <> System.get_env("PATH", "")}]
    end
  end

  defp env_count(name) do
    case Integer.parse(System.get_env(name, "")) do
      {count, ""} when count > 0 -> count
      _unset -> nil
    end
  end

  @doc """
  The Molecule scenarios `source` runs by a literal name in `LagrangeHost.Molecule.run/4`, sorted,
  or `nil` when a call names its scenario by anything but a literal, passes fewer or more arguments
  than a direct call, or the source does not parse (`testing/FR-1072`). A source with no such call
  names `[]`.
  """
  @spec scenarios(String.t()) :: [String.t()] | nil
  def scenarios(source) do
    with {:ok, ast} <- Code.string_to_quoted(source) do
      {_ast, calls} =
        Macro.prewalk(ast, [], fn
          {{:., _, [{:__aliases__, _, aliases}, :run]}, _, args} = node, acc ->
            if List.last(aliases) == :Molecule, do: {node, [args | acc]}, else: {node, acc}

          node, acc ->
            {node, acc}
        end)

      names = for [_config, _root, name | _opts] <- calls, is_binary(name), do: name

      if length(names) == length(calls) and Enum.all?(calls, &(length(&1) in [3, 4])),
        do: names |> Enum.uniq() |> Enum.sort(),
        else: nil
    else
      _unparsed -> nil
    end
  end
end
