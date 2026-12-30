defmodule Ops.Gates.Runs do
  @moduledoc "The step and fix bodies `Ops.Gates` names that are not a single Mix task (`verification/FR-044`)."

  alias Gatehouse.BoundaryOptOuts
  alias Gatehouse.Tests.BuildRegistry
  alias Gatehouse.Tests.DepBuilds

  @root Path.expand("../../..", __DIR__)
  @boundary_warning ~r/^.*warning: .*(?:not included in any boundary|forbidden reference|is not exported by its owner boundary|unknown boundary).*$(?:\n  \S.*$)*/m
  @test_warning ~r/^\s*warning: .*$(?:\n(?!\s*warning:).*$)*?\n\s*(?:└─|\\x\{2514\}\\x\{2500\}) test\/\S+/mu
  @compile_tail 15
  @boundary "boundary.packages"
  @gettext "gettext"
  @alone ~w(lagrange_engine lagrange_kernel lagrange_billing lagrange_storage lagrange_model_access lagrange_resource)
  @warning ~r/^\s*warning: .*$(?:\n(?!\s*warning:)\s+\S.*$)*/m
  @error ~r/^\s*(?:error: |\*\* \()/m

  def lower_hygiene do
    Ops.Gates.SourceRules.load()

    for path <- Gatehouse.SourceRules.TestHygiene.lower(@root),
        do: Mix.shell().info("lowered: #{path}")
  end

  def repoint do
    for %{change: change, test: test, to: to} <- Gatehouse.OpenSpec.PromotedPointers.fix(@root),
        do: Mix.shell().info("promoted: #{change} #{test} -> #{to}")

    case @root |> Gatehouse.OpenSpec.GraderRefs.fix() |> Gatehouse.OpenSpec.GraderRefs.report() do
      "" -> :ok
      report -> Mix.shell().info(String.trim_trailing(report))
    end
  end

  @doc """
  Compiles each package in `dirs` (every covered package when empty) and fails
  on a boundary warning, naming its module; then checks coverage
  (`verification/FR-089`, `FR-090`). A package that does not compile fails the
  step too, because its boundaries went unread (`testing/FR-924`). Boundary
  checks a current build from its stored references, so a package recompiles
  everything only when those are missing or another Boundary version wrote
  them (`testing/FR-1054`). With `dirs` given, it also loads each package's
  test files with warnings as errors and runs no test (`verification/FR-1173`).

  A kernel package compiles with warnings as errors, and a warning there is
  that package failing to compile alone (`testing/FR-1363`).

  With `dirs` empty, a package whose input hash holds a pass is printed as
  passed on it and not compiled, and each package that compiled clean
  records its hash (`testing/FR-1125`, `Gatehouse.ProjectKey`). `opts`:
  `compile:` compiles one package, `(project, root, env -> {project, status,
  output})`; `mix:` names the `mix` executable to run (a stub in tests).
  """
  def boundary_packages(dirs, root \\ @root, opts \\ []) do
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(root, "deps")}]
    mix = Keyword.get(opts, :mix, "mix")
    compile = Keyword.get(opts, :compile, &compile_package(&1, &2, &3, mix))

    projects = boundary_projects(root, dirs)
    {due, keys} = boundary_split(dirs, root, projects)
    if dirs == [], do: Enum.each(projects -- due, &BuildRegistry.mark(@boundary, &1, :done))

    results =
      due
      |> tap(&Ops.Lanes.seed_builds(root, &1))
      |> Gatehouse.Tests.Lanes.side_by_side("compile", &built(compile.(&1, root, env), dirs))

    Gatehouse.ProjectKey.record(
      root,
      for(result <- results, boundary_failures(result) == [], do: elem(result, 0)),
      keys
    )

    failures =
      Enum.flat_map(results, &boundary_failures/1) ++ test_loads(dirs, results, root, env)

    coverage =
      case Gatehouse.BoundaryCoverage.verdict(root) do
        {:ok, _report} -> []
        {:error, report} -> [report]
      end

    case failures ++ coverage do
      [] ->
        BuildRegistry.finish(@boundary, :done)
        Mix.shell().info("boundary.packages: clean")

      problems ->
        BuildRegistry.finish(@boundary, :failed)
        Mix.raise("boundary.packages report:\n" <> Enum.join(problems, "\n"))
    end
  end

  @doc """
  The build writers of a push gate that report per package, each with the
  projects it may build, for `Gatehouse.Tests.BuildRegistry` (`testing/FR-1124`).
  """
  def build_writers(root \\ @root),
    do: %{@boundary => boundary_projects(root, []), @gettext => catalogue_projects(root)}

  defp catalogue_projects(root) do
    for dir <- Path.wildcard(Path.join(root, "packages/*/priv/gettext")),
        do: Path.relative_to(Path.dirname(Path.dirname(dir)), root)
  end

  defp boundary_projects(root, dirs) do
    for project <- Gatehouse.BoundaryCoverage.covered(root),
        String.starts_with?(project, "packages/"),
        dirs == [] or project in dirs,
        do: project
  end

  # testing/FR-1124: on a whole run a package's lanes may start once it
  # compiled; on the diff its test files load next, so its build is held
  # until the step ends.
  defp built({project, status, _output} = result, []) do
    BuildRegistry.mark(@boundary, project, if(status == 0, do: :done, else: :failed))
    result
  end

  defp built(result, _dirs), do: result

  defp compile_package(project, root, env, mix) do
    marked = DepBuilds.mark_stale(Path.join(root, project), env)

    args =
      ["compile", "--no-protocol-consolidation"] ++
        strict(project) ++ force(root, project, marked)

    {output, status} =
      Gatehouse.CodeLinks.compile([mix | args],
        root: root,
        cd: Path.join(root, project),
        env: env
      )

    {project, status, output}
  end

  # testing/FR-1125: a whole run skips a package whose files, runtime path
  # dependencies, lock, config and boundary settings passed; a run on the
  # diff also loads test files, which the hash does not hold, so it skips none.
  defp boundary_split([], root, projects) do
    Gatehouse.ProjectKey.split(root, "boundary.packages", projects,
      deps: :runtime,
      globs: ["mix.lock", "config/**", "ops/baselines/boundary_*"],
      salt: [
        inspect(Gatehouse.Config.section(:boundary, root)),
        boundary_version(),
        inspect(__MODULE__.module_info(:md5)),
        inspect(Gatehouse.ProjectKey.module_info(:md5))
      ]
    )
  end

  defp boundary_split(_dirs, _root, projects), do: {projects, %{}}

  defp strict(project), do: if(kernel?(project), do: ["--warnings-as-errors"], else: [])

  defp kernel?(project), do: Path.basename(project) in @alone

  defp force(root, project, marked) do
    manifest = Path.join([root, project, "_build/test/lib", Path.basename(project), ".mix"])
    references = Path.join(manifest, "compile.boundary_references")

    if File.regular?(references) and stored_version(manifest) == boundary_version() and
         not marked?(marked),
       do: [],
       else: ["--force"]
  end

  # testing/FR-1547: a directory whose stale dependents were marked compiles whole once.
  defp marked?(marked), do: Enum.any?(marked, fn {_lib, apps} -> apps != [] end)

  defp stored_version(manifest) do
    case File.read(Path.join(manifest, "compile.boundary_view_v2")) do
      {:ok, view} -> :erlang.binary_to_term(view)[:version]
      {:error, _} -> nil
    end
  end

  defp boundary_version do
    Application.load(:boundary)
    to_string(Application.spec(:boundary, :vsn))
  end

  defp boundary_failures({project, status, output}) do
    case {Regex.scan(@boundary_warning, output), status} do
      {[], 0} ->
        []

      {[], _failed} ->
        [alone_failure(project, output)]

      {warnings, _status} ->
        ["#{project}:\n" <> Enum.map_join(warnings, "\n", &warning/1)]
    end
  end

  defp alone_failure(project, output) do
    warnings = if kernel?(project) and not (output =~ @error), do: Regex.scan(@warning, output)

    if warnings in [nil, []],
      do: "#{project}: does not compile, so its boundaries were not checked\n" <> tail(output),
      else: "#{project}: does not compile alone\n" <> Enum.map_join(warnings, "\n", &warning/1)
  end

  defp test_loads([], _results, _root, _env), do: []

  defp test_loads(_dirs, results, root, env) do
    for(
      {project, 0, _output} <- results,
      File.dir?(Path.join([root, project, "test"])),
      do: project
    )
    |> Gatehouse.Tests.Lanes.side_by_side("load tests", fn project ->
      {output, status} =
        System.cmd("mix", ["test", "--warnings-as-errors", "--dry-run"],
          cd: Path.join(root, project),
          env: [{"LAGRANGE_TEST_DB_NAME", load_database(project)} | env],
          stderr_to_stdout: true
        )

      {project, status, output}
    end)
    |> Enum.flat_map(&load_failures/1)
  end

  # Two packages' test support may create the same table from different migrations.
  defp load_database(project) do
    base = System.get_env("LAGRANGE_TEST_DB_NAME", "lagrange_kernel_test")
    base <> "_" <> Path.basename(project)
  end

  defp load_failures({_project, 0, _output}), do: []

  defp load_failures({project, _status, output}) do
    case Regex.scan(@test_warning, output) do
      [] ->
        ["#{project}: its test files do not load\n" <> tail(output)]

      warnings ->
        ["#{project}: warnings in its test files\n" <> Enum.map_join(warnings, "\n", &warning/1)]
    end
  end

  defp warning([text]) do
    text
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&String.starts_with?(&1, "See https://hexdocs.pm/boundary/"))
    |> Enum.join("\n    ")
    |> then(&("  " <> &1))
  end

  defp tail(output) do
    output
    |> String.trim_trailing()
    |> String.split("\n")
    |> Enum.take(-@compile_tail)
    |> Enum.map_join("\n", &("  " <> &1))
  end

  @doc """
  Fails unless each package's committed catalogue under `priv/gettext` is
  what `mix gettext.extract --merge` there writes: its `.pot` files are
  fresh, and merging them into a copy changes no `.po`.

  A package whose project hash holds a pass is printed passed on its hash
  and not extracted, and a fresh package records its hash
  (`testing/FR-1290`, `Gatehouse.ProjectKey`); `mix check --all` extracts
  every one. Each package is reported to the build registry, a skipped one at
  once (`testing/FR-1426`). `opts`: `check:` judges one package, `(root, project ->
  [problem])`, and replaces the build seeding and the extract. `mix:` names the `mix` executable of the extract.
  """
  def catalogues(root \\ @root, opts \\ []) do
    projects = catalogue_projects(root)

    {due, keys} =
      Gatehouse.ProjectKey.split(root, @gettext, projects,
        deps: :runtime,
        dep_filter: message_source(root),
        globs: ["mix.lock"],
        salt: [
          Gatehouse.Sobelow.lock_row(root, "gettext"),
          inspect(__MODULE__.module_info(:md5)),
          inspect(Gatehouse.ProjectKey.module_info(:md5))
        ]
      )

    Enum.each(projects -- due, &BuildRegistry.mark(@gettext, &1, :done))

    check =
      Keyword.get_lazy(opts, :check, fn ->
        Ops.Lanes.seed_builds(root, due)
        &stale_catalogue(&1, &2, Keyword.get(opts, :mix, "mix"))
      end)

    results = for project <- due, do: {project, catalogue(check, root, project)}
    Gatehouse.ProjectKey.record(root, for({project, []} <- results, do: project), keys)

    case Enum.flat_map(results, &elem(&1, 1)) do
      [] -> Mix.shell().info("gettext: #{length(due)} catalogues fresh")
      problems -> Mix.raise("gettext report:\n" <> Enum.join(problems, "\n"))
    end
  end

  # A dependency's file can add a message to a package's catalogue only
  # when it names gettext, as a macro emitting one must, or is its mix.exs.
  defp message_source(root) do
    named =
      case System.cmd(
             "git",
             ["grep", "--untracked", "-l", "-i", "-I", "gettext", "--", "packages/*/lib/**"],
             cd: root,
             stderr_to_stdout: true
           ) do
        {out, 0} -> MapSet.new(String.split(out, "\n", trim: true))
        _none -> MapSet.new()
      end

    &(MapSet.member?(named, &1) or Path.basename(&1) == "mix.exs")
  end

  defp catalogue(check, root, project) do
    problems = check.(root, project)
    BuildRegistry.mark(@gettext, project, if(problems == [], do: :done, else: :failed))
    problems
  end

  defp stale_catalogue(root, project, mix) do
    dir = Path.join(root, project)
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(root, "deps")}]
    DepBuilds.mark_stale(dir, env)
    catalogue = Path.join(dir, "priv/gettext")

    Gatehouse.TempPath.with_path("gettext", fn copy ->
      File.cp_r!(catalogue, copy)

      case System.cmd(
             mix,
             ["do", "gettext.extract", "--check-up-to-date", "+", "gettext.merge", copy],
             cd: dir,
             env: env,
             stderr_to_stdout: true
           ) do
        {_output, 0} -> unmerged(project, dir, copy)
        {output, _status} -> ["#{project}: a fresh extract differs\n" <> tail(output)]
      end
    end)
  end

  defp unmerged(project, dir, copy) do
    for po <- Path.wildcard(Path.join(copy, "*/LC_MESSAGES/*.po")),
        committed = Path.join([dir, "priv/gettext", Path.relative_to(po, copy)]),
        File.read(committed) != {:ok, File.read!(po)},
        do: "#{project}: #{Path.relative_to(committed, dir)} is unmerged"
  end

  @doc """
  Installs, boots and runs the starter product (`Ops.Starter.check/1`),
  unless the hashes of all its packages together hold a pass: then it
  returns `:earlier`, counted with the steps passed earlier
  (`testing/FR-1289`, `testing/FR-1306`). A pass records them; `mix check
  --all` always runs it. `opts`: `packages:` (names under `packages/`) and
  `check:` `(root -> :ok)`.
  """
  def starter(root \\ @root, opts \\ []) do
    packages =
      for name <- Keyword.get(opts, :packages, Ops.Starter.packages()), do: "packages/" <> name

    key = starter_key(root, packages)

    if key && Gatehouse.StepKey.recorded(Gatehouse.StepKey.store(root), key) != :none do
      Mix.shell().info("starter: passed on its hash #{String.slice(key, 0, 12)}")
      :earlier
    else
      Keyword.get(opts, :check, &Ops.Starter.check/1).(root)
      Gatehouse.ProjectKey.record(root, ["starter"], %{"starter" => key})
    end
  end

  # One key over every starter package's hash, nil unless each has one.
  defp starter_key(root, packages) do
    keys =
      Gatehouse.ProjectKey.keys(root, "starter", packages,
        deps: :runtime,
        globs: ["mix.lock", "config/**"],
        salt: [
          inspect(__MODULE__.module_info(:md5)),
          inspect(Gatehouse.ProjectKey.module_info(:md5))
        ]
      )

    if packages != [] and map_size(keys) == length(packages) do
      salt = inspect(Ops.Starter.module_info(:md5))
      parts = [salt | keys |> Enum.sort() |> Enum.map(&elem(&1, 1))]
      :crypto.hash(:sha256, Enum.join(parts, "\n")) |> Base.encode16(case: :lower)
    end
  end

  def package_surface do
    switched_off_boundaries()
    Mix.Task.rerun("gatehouse.api", [])
    cheat_sheets()
    Gatehouse.ExtensionPoints.main(@root)
    outcome = Gatehouse.PackageSurface.main([], @root)
    Ops.KitSurface.main()
    outcome
  end

  @doc """
  Raises naming each package with more boundaries that set `check: [in: false` or `out: false` than
  its row of the `boundary:` baseline, and each such file `HEAD` does not hold (`platform/FR-144`).
  """
  def switched_off_boundaries(root \\ @root) do
    relative = BoundaryOptOuts.baseline_path(root)
    path = Path.join(root, relative)
    baseline = if File.regular?(path), do: BoundaryOptOuts.read(File.read!(path)), else: %{}
    opt_outs = BoundaryOptOuts.measure(root)
    previous = BoundaryOptOuts.measure_at(root, "HEAD")
    counts = BoundaryOptOuts.counts(root, opt_outs)

    case BoundaryOptOuts.verdict(baseline, opt_outs, previous, counts, relative) do
      {:ok, _report} -> :ok
      {:error, report} -> Mix.raise(report)
    end
  end

  defp cheat_sheets do
    for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
        [_, list] <- [Regex.run(~r/spark\.cheat_sheets --extensions ([\w.,]+)/, File.read!(mix))] do
      dir = Path.dirname(mix)
      package = Path.basename(dir)

      case Enum.reject(String.split(list, ","), &cheat_sheet_matches?(dir, &1)) do
        [] ->
          Mix.shell().info("#{package}: cheat sheets match")

        stale ->
          Mix.raise(
            "#{package}: a DSL cheat sheet is stale (#{Enum.join(stale, ", ")}); " <>
              "run `mix cheat_sheets` in packages/#{package}"
          )
      end
    end
  end

  defp cheat_sheet_matches?(dir, extension) do
    module = Module.concat([extension])
    name = Spark.Mix.Helpers.extension_name(module, [])
    path = Path.join(dir, "documentation/dsls/DSL-#{name}.md")

    Code.ensure_loaded?(module) and File.read(path) == {:ok, Spark.CheatSheet.cheat_sheet(module)}
  end

  @doc """
  The `ops/test` files declaring a whole-tree closure whose key holds no pass
  in `store` (`testing/FR-1119`). Only the tag makes a guard: a test that lists
  the tree without it is a walker, which selection picks when the listing
  moves (`testing/FR-1624`).
  """
  def tree_guards_due(%Gatehouse.Tests.Closure.Graph{} = graph, store) do
    guards =
      for test <- graph.tests,
          String.starts_with?(test, "ops/test/"),
          Regex.match?(graph.settings.tree, Gatehouse.RawFile.read!(Path.join(graph.root, test))),
          do: test

    Gatehouse.Tests.Closure.unpassed_in(graph, store, guards)
  end

  @doc "Runs the whole-tree guards without a recorded pass in `ops`, recording what passes (`testing/FR-1119`)."
  def tree_guards do
    store = Gatehouse.Tests.Store.default(@root)
    graph = Gatehouse.Tests.Affected.graph(@root, store)

    case tree_guards_due(graph, store) do
      [] ->
        Mix.shell().info("tree_guards: every whole-tree guard recorded passing")

      due ->
        run = Gatehouse.Tests.Affected.selection(graph, store, due).run
        env = [{"GATEHOUSE_TEST_PASSES", run} | Ops.Lanes.suite_env("ops")]
        files = Enum.map(due, &Path.relative_to(&1, "ops"))

        case System.cmd("mix", ["test" | files],
               cd: Path.join(@root, "ops"),
               env: env,
               stderr_to_stdout: true
             ) do
          {_output, 0} -> Mix.shell().info("tree_guards: #{length(due)} files passed")
          {output, _status} -> Mix.raise("tree_guards failed:\n" <> from_first_failure(output))
        end
    end
  end

  @doc "A suite's `output` from its first failure on; all of it when it names none."
  def from_first_failure(output) do
    case Regex.split(~r/^(?=\s*1\) test )/m, output, parts: 2) do
      [_before, failures] -> failures
      [_whole] -> output
    end
  end

  @doc """
  Runs `mix lagrange_test_kit.inventory` in each package whose `config/test.exs` sets
  `inventory: :gate`; a fact no law covers fails the step naming the package (`testing/FR-1636`).
  """
  def platform_inventory do
    packages =
      for path <- Path.wildcard(Path.join(@root, "packages/*/config/test.exs")),
          File.read!(path) =~ "inventory: :gate",
          do: path |> Path.dirname() |> Path.dirname()

    failed =
      for package <- packages,
          {output, status} =
            System.cmd("mix", ["lagrange_test_kit.inventory"],
              cd: package,
              env: [
                {"MIX_ENV", "test"},
                {"MIX_DEPS_PATH", Path.join(@root, "deps")},
                {"MIX_BUILD_PATH", nil}
              ],
              stderr_to_stdout: true
            ),
          status != 0,
          do: "#{Path.relative_to(package, @root)}:\n#{output}"

    if failed != [], do: Mix.raise("platform_inventory failed:\n" <> Enum.join(failed, "\n"))

    Mix.shell().info("platform_inventory: #{length(packages)} packages hold")
  end

  def package_tests(argv, root \\ @root) do
    framework = Ops.PackageTests.packages(root)
    dirs = if argv == [], do: framework, else: Enum.filter(argv, &(&1 in framework))

    touched = Gatehouse.Touched.files(root)

    all =
      for dir <- dirs,
          touched? = Gatehouse.Touched.under?(touched, [dir]),
          {check, verdict, finding} <- Ops.PackageTests.report(Path.join(root, dir), touched?),
          do: {verdict, check, dir, finding}

    {hard, reported} = Enum.split_with(all, &(elem(&1, 0) == :blocking))

    for {_, check, dir, finding} <- reported,
        do:
          Mix.shell().info([
            :yellow,
            "  reported: #{where(dir, finding)} #{check}: #{finding.detail}"
          ])

    findings =
      for {_, check, dir, finding} <- hard,
          do: "  #{where(dir, finding)} #{check}: #{finding.detail}"

    if findings != [], do: Mix.raise("package tests report:\n" <> Enum.join(findings, "\n"))

    Mix.shell().info("package_tests: #{length(dirs)} packages clean")

    Gatehouse.Gates.reported(
      for {_, check, dir, finding} <- reported,
          do: "#{where(dir, finding)} #{check}: #{finding.detail}"
    )
  end

  defp where(dir, %{file: nil}), do: dir
  defp where(dir, %{file: file, line: nil}), do: "#{dir}/#{file}"
  defp where(dir, %{file: file, line: line}), do: "#{dir}/#{file}:#{line}"

  def gate_answers(argv) do
    roots = Gatehouse.Config.section(:boundary)[:roots]
    Mix.Task.rerun("lagrange.engine.gate_answers", ["--projects", roots | argv])
  end

  def test_put_env(argv) do
    case Ops.TestPutEnv.main(argv) do
      [] -> Mix.shell().info("test_put_env: clean")
      findings -> Mix.raise("test put_env report:\n" <> Enum.join(findings, "\n"))
    end
  end
end
