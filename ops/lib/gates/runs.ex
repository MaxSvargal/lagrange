defmodule Ops.Gates.Runs do
  @moduledoc "The step and fix bodies `Ops.Gates` names that are not a single Mix task (`verification/FR-044`)."

  @root Path.expand("../../..", __DIR__)
  @boundary_warning ~r/^.*warning: .*(?:not included in any boundary|forbidden reference|is not exported by its owner boundary|unknown boundary).*$/m

  def golden do
    case Ops.GoldenRepair.fix() |> Ops.GoldenRepair.report() do
      "" -> :ok
      report -> Mix.shell().info(String.trim_trailing(report))
    end
  end

  def lower_hygiene do
    Ops.Gates.SourceRules.load()

    for path <-
          Ops.Gates.SourceRules.TestHygiene.lower(@root) ++
            Ops.Gates.SourceRules.PlatformMechanics.lower(@root),
        do: Mix.shell().info("lowered: #{path}")
  end

  def write_tier_table do
    if Mix.Task.get("openspec.check"), do: Mix.Task.run("openspec.check", ["--write-tier-table"])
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
  (`verification/FR-089`, `FR-090`). A package that does not compile alone is
  reported as unchecked.
  """
  def boundary_packages(dirs, root \\ @root) do
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(root, "deps")}]

    results =
      for(
        project <- Gatehouse.BoundaryCoverage.covered(root),
        String.starts_with?(project, "packages/"),
        dirs == [] or project in dirs,
        do: project
      )
      |> Task.async_stream(
        fn project ->
          {output, status} =
            System.cmd("mix", ["compile", "--force"],
              cd: Path.join(root, project),
              env: env,
              stderr_to_stdout: true
            )

          {project, status, Regex.scan(@boundary_warning, output) |> Enum.map(&hd/1)}
        end,
        max_concurrency: max(div(System.schedulers_online(), 2), 1),
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)

    for {project, status, []} <- results,
        status != 0,
        do: Mix.shell().info("boundary.packages: #{project} does not compile alone; unchecked")

    failures =
      for {project, _status, [_ | _] = lines} <- results,
          do: "#{project}:\n" <> Enum.map_join(lines, "\n", &("  " <> String.trim(&1)))

    coverage =
      case Gatehouse.BoundaryCoverage.verdict(root) do
        {:ok, _report} -> []
        {:error, report} -> [report]
      end

    case failures ++ coverage do
      [] -> Mix.shell().info("boundary.packages: clean")
      problems -> Mix.raise("boundary.packages report:\n" <> Enum.join(problems, "\n"))
    end
  end

  def packages_compile_alone do
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(@root, "deps")}]

    for package <- [
          "lagrange_engine",
          "lagrange_platform",
          "lagrange_model_access",
          "lagrange_resource"
        ] do
      case System.cmd("mix", ["compile", "--warnings-as-errors"],
             cd: Path.join(@root, "packages/" <> package),
             env: env,
             stderr_to_stdout: true
           ) do
        {_output, 0} -> Mix.shell().info("#{package}: compiles alone")
        {output, _status} -> Mix.raise("#{package}: compile failed\n" <> output)
      end
    end

    Ops.Starter.check(@root)
  end

  def package_surface do
    Mix.Task.rerun("gatehouse.api", [])
    cheat_sheets()
    Gatehouse.PackageSurface.main([], @root)
    Ops.KitSurface.main()
  end

  defp cheat_sheets do
    for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
        File.read!(mix) =~ "cheat_sheets:" do
      dir = Path.dirname(mix)
      package = Path.basename(dir)

      case cheat_sheets_check(dir) do
        {_output, 0} ->
          Mix.shell().info("#{package}: cheat sheets match")

        {output, _status} ->
          Mix.raise(
            "#{package}: a DSL cheat sheet is stale; run `mix cheat_sheets` in packages/#{package}\n" <>
              output
          )
      end
    end
  end

  defp cheat_sheets_check(dir) do
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(@root, "deps")}]

    check = fn ->
      System.cmd("mix", ["cheat_sheets", "--check"], cd: dir, env: env, stderr_to_stdout: true)
    end

    case check.() do
      {output, status} when status != 0 ->
        if output =~ "requires igniter" do
          System.cmd("mix", ["deps.compile", "spark", "--force"],
            cd: dir,
            env: env,
            stderr_to_stdout: true
          )

          check.()
        else
          {output, status}
        end

      ok ->
        ok
    end
  end

  # A subprocess: the sync's `--check` halts the VM when it would write.
  def usage_rules_synced do
    case System.cmd("mix", ["usage_rules.sync", "--check"], cd: @root, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {output, _} ->
        Mix.raise("#{output}\nThe skills under .claude/skills/ lag their usage rules.")
    end
  end

  # In the app: from the umbrella root, `priv/gettext` resolves against the root.
  @codegen_projects [
    {"packages/lagrange_platform", :lagrange_platform},
    {"packages/lagrange_model_access", :lagrange_model_access},
    {"packages/lagrange_engine", :lagrange_engine},
    {"packages/lagrange_observability", :lagrange_observability},
    {"apps/axonn", :axonn}
  ]

  @doc "Each project that owns migrations, with the app whose `ash_domains` are its own."
  def codegen_projects, do: @codegen_projects

  @doc "The `mix ash.codegen` arguments that check one project's domains against its own snapshots and migrations."
  @spec codegen_args(String.t()) :: [String.t()]
  def codegen_args(dir) do
    {^dir, app} = List.keyfind(@codegen_projects, dir, 0)

    [
      "--check",
      "--domains",
      Enum.map_join(domains_of(app), ",", &inspect/1),
      "--snapshot-path",
      Path.join([@root, dir, "priv/resource_snapshots"]),
      "--migration-path",
      Path.join([@root, dir, "priv/repo/migrations"])
    ]
  end

  @doc "Every Ash domain the projects that own migrations name."
  def ash_domains, do: @codegen_projects |> Enum.flat_map(&domains_of(elem(&1, 1))) |> Enum.uniq()

  defp domains_of(app), do: Application.get_env(app, :ash_domains, [])

  def ash_codegen(dirs) do
    dirs = if dirs == [], do: Enum.map(@codegen_projects, &elem(&1, 0)), else: dirs

    failed =
      for dir <- dirs, not codegen_current?(dir), do: dir

    if failed == [],
      do: :ok,
      else: {:error, "pending code generation in #{Enum.join(failed, ", ")}"}
  end

  defp codegen_current?(dir) do
    Mix.shell().info("ash.codegen --check: #{dir}")
    Mix.Task.get!("ash.codegen").run(codegen_args(dir))
    true
  rescue
    error ->
      Mix.shell().error(Exception.message(error))
      false
  catch
    :exit, _ -> false
  end

  # In dev: the test env registers fixture pipelines whose step labels would enter `vocabulary`.
  def gettext_extracted do
    case System.cmd("mix", ["gettext.extract", "--check-up-to-date"],
           cd: Path.join(@root, "apps/axonn_web"),
           env: [{"MIX_ENV", "dev"}],
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        :ok

      {output, _} ->
        Mix.raise("""
        #{output}
        Fix: run `MIX_ENV=dev mix gettext.extract --merge` in apps/axonn_web, then translate
        the new msgids in priv/gettext/ru/LC_MESSAGES.
        """)
    end
  end

  def shellcheck(paths) do
    case System.cmd(Path.join(@root, "ops/scripts/shellcheck.sh"), paths,
           stderr_to_stdout: true,
           cd: @root
         ) do
      {output, 0} -> Mix.shell().info(output)
      {output, _} -> Mix.raise(output)
    end
  end

  def lock_audit(argv) do
    Mix.Task.run("sandbox.prewarm_audit", argv)
    Mix.Task.rerun("sandbox.prewarm_audit", [@root])

    for lock <- Path.wildcard(Path.join(@root, "apps/*/assets/package-lock.json")) do
      dir = Path.dirname(lock)

      {output, status} =
        System.cmd("npm", ~w(audit --omit=dev --audit-level=high),
          stderr_to_stdout: true,
          cd: dir
        )

      cond do
        status == 0 ->
          :ok

        output =~ "# npm audit report" ->
          Mix.raise(output)

        true ->
          Mix.shell().info("npm audit #{Path.relative_to(dir, @root)}: not checked; passing")
      end
    end
  end

  @doc "Scans `apps/axonn` and every package, each against its own `.sobelow-skips`."
  def sobelow(argv) do
    app = Path.join(@root, "apps/axonn")

    packages =
      for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")), do: Path.dirname(mix)

    failures =
      [
        {"apps/axonn", []}
        | Enum.map(
            packages,
            &{Path.relative_to(&1, @root), ["--root", &1, "--threshold", "medium"]}
          )
      ]
      |> Task.async_stream(
        fn {project, args} ->
          {output, status} =
            System.cmd("mix", ["sobelow", "--skip", "--exit", "medium"] ++ args ++ argv,
              cd: app,
              stderr_to_stdout: true
            )

          {project, status, output}
        end,
        max_concurrency: max(div(System.schedulers_online(), 2), 1),
        timeout: :infinity
      )
      |> Enum.flat_map(fn
        {:ok, {_project, 0, _output}} -> []
        {:ok, {project, _status, output}} -> ["#{project}:\n#{output}"]
      end)

    case failures do
      [] -> Mix.shell().info("sobelow: apps/axonn and #{length(packages)} packages clean")
      reports -> Mix.raise("sobelow report:\n" <> Enum.join(reports, "\n"))
    end
  end

  def ansible_lint do
    case System.cmd(Path.join(@root, "ops/scripts/ansible-lint.sh"), [],
           stderr_to_stdout: true,
           cd: @root
         ) do
      {output, 0} -> Mix.shell().info(output)
      {output, _} -> Mix.raise(output)
    end
  end

  def prewarm_lock, do: Mix.Task.rerun("lagrange_gen.prewarm.lock", [])

  def check(module) do
    case Gatehouse.Gates.run_check(module, @root) do
      {:ok, text} -> Mix.shell().info(text)
      {:failed, text} -> Mix.raise(text)
    end
  end

  def package_tests(argv) do
    framework = Ops.PackageTests.packages(@root)
    dirs = if argv == [], do: framework, else: Enum.filter(argv, &(&1 in framework))

    all =
      for dir <- dirs,
          {check, finding} <- Gatehouse.Tests.SuiteChecks.report(Path.join(@root, dir)),
          do: {check, dir, finding}

    {hard, reported} = Enum.split_with(all, fn {_, _, finding} -> !finding[:report] end)

    for {check, dir, finding} <- reported,
        do:
          Mix.shell().info([
            :yellow,
            "  reported: #{where(dir, finding)} #{check}: #{finding.detail}"
          ])

    findings =
      for {check, dir, finding} <- hard,
          do: "  #{where(dir, finding)} #{check}: #{finding.detail}"

    if findings == [],
      do: Mix.shell().info("package_tests: #{length(dirs)} packages clean"),
      else: Mix.raise("package tests report:\n" <> Enum.join(findings, "\n"))
  end

  @test_system ~S"ops/lib/|Ops\.(Gates|TestClosure|ProductTests|PackageTests|Mutation|Bookkeeping|ReferenceLayers)|Mix\.Tasks\.(Axonn\.)?Test\."

  def test_system do
    app = Path.join(@root, "apps/axonn")

    {listed, 0} =
      System.cmd("git", ["grep", "-lE", @test_system, "--", "test/*_test.exs"], cd: app)

    store = Gatehouse.Tests.Store.default(@root)
    graph = Gatehouse.Tests.Affected.graph(@root, store)
    listed = for file <- String.split(listed), do: Path.join("apps/axonn", file)

    case Gatehouse.Tests.Closure.unpassed_in(graph, store, listed) do
      [] ->
        Mix.shell().info("test_system: #{length(listed)} files, every one recorded passing")

      due ->
        selection = Gatehouse.Tests.Affected.selection(graph, store, due)

        tmp = Path.join(System.tmp_dir!(), "axonn-test-system-#{System.pid()}")
        File.mkdir_p!(tmp)

        env = [
          {"MIX_ENV", "test"},
          {"GATEHOUSE_TEST_PASSES", selection.run},
          {"TMPDIR", tmp <> "/"}
        ]

        args =
          ["test", "--max-cases", to_string(Gatehouse.Tests.Lanes.max_cases(Ops.Lanes))] ++
            Enum.map(due, &Path.relative_to(&1, "apps/axonn"))

        {out, status} =
          Gatehouse.Tests.Lanes.with_slot(Ops.Lanes, fn ->
            System.cmd("mix", args, cd: app, env: env, into: "", stderr_to_stdout: true)
          end)

        File.rm_rf(tmp)

        IO.write(out)

        if status != 0, do: Mix.raise("test_system: the tests above failed")
    end
  end

  @test_ports ~w(AXONN_WEB_TEST_PORT AXONN_FRAME_TEST_PORT AXONN_GALLERY_TEST_PORT)

  def package_repeat(runs) do
    Gatehouse.Tests.Repeat.packages(@root, Ops.PackageTests.packages(@root), runs,
      ports: @test_ports,
      env: [{"MIX_DEPS_PATH", Path.join(@root, "deps")}]
    )
  end

  def product_tests(argv) do
    paths = argv -- ["--all"]
    whole? = paths == [] or "--all" in argv

    changed =
      Enum.group_by(paths, &Gatehouse.Tests.SuiteChecks.owner(&1, Ops.ProductTests.apps()))

    apps =
      if whole?, do: Ops.ProductTests.apps(), else: Enum.reject(Map.keys(changed), &is_nil/1)

    added = added_lines(paths)

    all =
      for app <- Enum.sort(apps),
          dir = Path.join(@root, app),
          files = for(path <- Map.get(changed, app, []), do: Path.relative_to(path, app)),
          lines = Map.new(files, &{&1, Map.get(added, Path.join(app, &1), :all)}),
          finding <- product_findings(dir, lines, whole?),
          do: {app, finding}

    {hard, reported} = Enum.split_with(all, fn {_, finding} -> !finding[:report] end)

    for {app, finding} <- reported,
        do: Mix.shell().info([:yellow, "  reported: #{where(app, finding)} #{finding.detail}"])

    links =
      for finding <-
            Gatehouse.OpenSpec.ScenarioLinks.for_diff(@root, if(whole?, do: [], else: paths)),
          do: "  #{finding.file}#{if finding.line, do: ":#{finding.line}"} #{finding.message}"

    findings =
      for({app, finding} <- hard, do: "  #{where(app, finding)} #{finding.detail}") ++ links

    if findings == [],
      do: Mix.shell().info("product_tests: #{length(apps)} apps clean"),
      else: Mix.raise("product tests report:\n" <> Enum.join(findings, "\n"))
  end

  defp product_findings(dir, lines, whole?) do
    over =
      case Ops.ProductTests.check(dir, if(whole?, do: [], else: [changed: Map.keys(lines)])) do
        {:ok, []} -> []
        {:over, findings} -> findings
      end

    scans =
      for finding <- Ops.PackageTests.findings(dir, :sync),
          added_line?(Map.get(lines, finding.file), finding.line),
          do: finding

    over ++ scans
  end

  defp added_line?(nil, _line), do: false
  defp added_line?(:all, _line), do: true
  defp added_line?(lines, line), do: MapSet.member?(lines, line)

  defp added_lines([]), do: %{}

  defp added_lines(paths) do
    {diff, _status} =
      System.cmd(
        "git",
        ["diff", "--unified=0", "--no-color", "--no-ext-diff", "HEAD", "--" | paths],
        cd: @root
      )

    diff
    |> String.split("\n")
    |> Enum.reduce({%{}, nil}, fn line, {acc, file} ->
      case {line, Regex.run(~r/^@@ -\S+ \+(\d+)(?:,(\d+))? @@/, line)} do
        {"+++ b/" <> path, _} ->
          {Map.put_new(acc, path, MapSet.new()), path}

        {_, [_, start | count]} when file != nil ->
          start = String.to_integer(start)
          count = String.to_integer(List.first(count, "1"))

          {Map.update!(acc, file, &MapSet.union(&1, MapSet.new(start..(start + count - 1)//1))),
           file}

        _ ->
          {acc, file}
      end
    end)
    |> elem(0)
  end

  @fixture_tests ~r{promoted/(.*/)?support/|/contract/(support|fixtures)/}

  def product_repeat(runs) do
    Gatehouse.Tests.Repeat.product(@root, runs,
      apps: Ops.ProductTests.apps(),
      ignore: @fixture_tests,
      ports: @test_ports,
      env: [{"AXONN_TEST_FRESH_DB", "1"}],
      batch: repeat_batch_size(),
      prepare: &assets_decided/3
    )
  end

  @doc "`Gatehouse.Tests.Repeat.selection/4` over Axonn's product apps."
  @spec repeat_selection([String.t()], Path.t()) :: [String.t()]
  def repeat_selection(changed, root),
    do: Gatehouse.Tests.Repeat.selection(changed, root, Ops.ProductTests.apps(), @fixture_tests)

  defp repeat_batch_size do
    case Integer.parse(System.get_env("AXONN_REPEAT_BATCH", "")) do
      {size, ""} when size > 0 -> size
      _ -> 100
    end
  end

  defp assets_decided("apps/axonn_web", dir, files) do
    case System.cmd("mix", ["axonn_web.test.assets" | files],
           cd: dir,
           env: [{"MIX_ENV", "test"}],
           stderr_to_stdout: true
         ) do
      {_out, 0} -> :ok
      {out, status} -> Mix.raise("`mix axonn_web.test.assets` exited #{status}:\n#{out}")
    end

    [{"AXONN_WEB_ASSETS_DECIDED", "1"}]
  end

  defp assets_decided(_app, _dir, _files), do: []

  defp where(dir, %{file: nil}), do: dir
  defp where(dir, %{file: file, line: nil}), do: "#{dir}/#{file}"
  defp where(dir, %{file: file, line: line}), do: "#{dir}/#{file}:#{line}"

  def source_rules do
    Ops.Gates.SourceRules.main([])
  end

  def quarantine do
    {failing, reported} = Gatehouse.Tests.Quarantine.main(@root)

    for line <- reported, do: Mix.shell().info([:yellow, "  reported:" <> line])

    case failing do
      [] -> Mix.shell().info("quarantine: clean")
      findings -> Mix.raise("quarantine report:\n" <> Enum.join(findings, "\n"))
    end
  end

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

  def journey_acts(argv) do
    case Ops.JourneyActs.main(argv) do
      [] -> Mix.shell().info("journey_acts: clean")
      findings -> Mix.raise("journey acts report:\n" <> Enum.join(findings, "\n"))
    end
  end

  def canvas_editor_tests do
    package = Path.join(@root, "apps/axonn_web/assets/canvas-editor")
    tests = Path.wildcard(Path.join(package, "test/*.test.js"))

    case System.cmd("node", ["--test" | tests], cd: package, stderr_to_stdout: true) do
      {_output, 0} -> Mix.shell().info("canvas_editor: #{length(tests)} test files green")
      {output, _status} -> Mix.raise("canvas_editor: node --test failed\n" <> output)
    end
  end
end
