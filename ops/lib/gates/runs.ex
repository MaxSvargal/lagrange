defmodule Ops.Gates.Runs do
  @moduledoc "The step and fix bodies `Ops.Gates` names that are not a single Mix task (`verification/FR-044`)."

  @root Path.expand("../../..", __DIR__)
  @boundary_warning ~r/^.*warning: .*(?:not included in any boundary|forbidden reference|is not exported by its owner boundary|unknown boundary).*$/m

  def lower_hygiene do
    Ops.Gates.SourceRules.load()

    for path <-
          Ops.Gates.SourceRules.TestHygiene.lower(@root) ++
            Ops.Gates.SourceRules.PlatformMechanics.lower(@root),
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

  @codegen_projects [
    {"packages/lagrange_platform", :lagrange_platform},
    {"packages/lagrange_model_access", :lagrange_model_access},
    {"packages/lagrange_engine", :lagrange_engine},
    {"packages/lagrange_observability", :lagrange_observability}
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

  def shellcheck(paths) do
    case System.cmd(Path.join(@root, "ops/scripts/shellcheck.sh"), paths,
           stderr_to_stdout: true,
           cd: @root
         ) do
      {output, 0} -> Mix.shell().info(output)
      {output, _} -> Mix.raise(output)
    end
  end

  @doc "Scans every package against its own `.sobelow-skips`."
  def sobelow(argv) do
    packages =
      for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")), do: Path.dirname(mix)

    failures =
      packages
      |> Task.async_stream(
        fn dir ->
          {output, status} =
            System.cmd(
              "mix",
              ["sobelow", "--skip", "--exit", "medium", "--root", dir, "--threshold", "medium"] ++
                argv,
              cd: @root,
              stderr_to_stdout: true
            )

          {Path.relative_to(dir, @root), status, output}
        end,
        max_concurrency: max(div(System.schedulers_online(), 2), 1),
        timeout: :infinity
      )
      |> Enum.flat_map(fn
        {:ok, {_project, 0, _output}} -> []
        {:ok, {project, _status, output}} -> ["#{project}:\n#{output}"]
      end)

    case failures do
      [] -> Mix.shell().info("sobelow: #{length(packages)} packages clean")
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

  def package_repeat(runs) do
    Gatehouse.Tests.Repeat.packages(@root, Ops.PackageTests.packages(@root), runs,
      env: [{"MIX_DEPS_PATH", Path.join(@root, "deps")}]
    )
  end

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
end
