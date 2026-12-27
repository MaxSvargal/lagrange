defmodule Gatehouse.Steps do
  @moduledoc """
  The built-in steps a keyword `gates:` names: `:compile`, `:"deps.unlock"`,
  `:format`, `:credo`, `:quarantine`, `:graph`, `:"test.affected"`, `:doc_rules`,
  `:codemap`, `:complexity`, `:deprecations`, `:"deps.audit"`, `:registries`,
  `:tier`, `:connection`, `:ash_codegen`, `:sobelow`, `:source_rules`, `:text`,
  `:doc_links`, `:prompt_names`, `:rule_checks`, `:doctests`, `:dsl_examples`, `:dsl_rules`, `:readonly`, `:settings`, `:test_integrity`, `:usage_rules`, `:shebang_mode`, `:shellcheck`, `:alias_check`, `:template_lock`, `:migrations`, `:domain_boundaries`, `:ceilings`, `:retired_helpers`, `:time_budget`, `:upstream_pins`, `:generated`, `:"generated.heavy"` and `:deps_own`, plus
  `{name, check_module}` for a `Gatehouse.Check`,
  `{name, {:mix, [task | args]}, options}` for a product task, and an extension's own
  `Gatehouse.Step`. `Gatehouse.Preset` names the
  steps of a preset (`testing/FR-1132`).
  """
  @moduledoc tier: :public

  alias Gatehouse.Step

  @compile_step "compile"
  @credo_schedulers 8
  @runs %{"compile" => ["compile.all"]}
  @tier_ceiling "openspec/internal-framework-references.ceiling"
  @connection_ceiling "connection.ceiling"

  @doc "The default steps of `gate`."
  def defaults(:prepush), do: defaults(:precommit) ++ [:"test.affected"]
  def defaults(_gate), do: [:compile, :"deps.unlock", :format, :quarantine]

  @type entry ::
          atom()
          | {atom() | String.t(), module()}
          | Step.t()
          | {atom() | String.t(), {:mix, [String.t(), ...]}, keyword()}

  @doc "The steps the entries name, in order."
  @spec build([entry()]) :: [Step.t()]
  def build(entries), do: Enum.map(entries, &step/1)

  @doc "The built-in step an entry names."
  @spec step(entry()) :: Step.t()
  def step(:compile) do
    %Step{
      name: @compile_step,
      tier: :cheap,
      checks: "compiles with warnings as errors",
      command: "compile --warnings-as-errors",
      run: task("compile", ["--warnings-as-errors"]),
      fix: {:edit, "the file and line the compiler above"}
    }
  end

  def step(:"deps.unlock") do
    %Step{
      name: "deps.unlock",
      tier: :cheap,
      checks: "no unused entry in mix.lock",
      command: "deps.unlock --check-unused",
      run: fn _argv -> subprocess("deps.unlock", ["--check-unused"]) end,
      load: :steady,
      fix: {:run, "mix deps.unlock --unused"}
    }
  end

  def step(:credo) do
    %Step{
      name: "credo",
      checks: "Credo in strict mode on the selected sources",
      command: "credo --strict",
      scope: "credo",
      needs: [@compile_step],
      load: :steady,
      run: task("credo", ["--strict"]),
      fix: {:edit, "the findings of mix credo --strict"}
    }
  end

  def step(:format) do
    %Step{
      name: "format",
      tier: :cheap,
      checks: "the formatter would change nothing",
      command: "format --check-formatted",
      scope: "format",
      run: fn argv ->
        Gatehouse.StaticCheck.parse!()
        Mix.Task.run("format", ["--check-formatted" | argv])
      end,
      load: :steady,
      fix: {:run, "mix format"}
    }
  end

  def step(:quarantine) do
    %Step{
      name: "quarantine",
      checks: "quarantine tags are owned and dated; the cap is reported",
      command: "gatehouse.quarantine --check",
      run: task("gatehouse.quarantine", ["--check", "--gate", "precommit"]),
      fix: {:edit, "fix the test above, drop its tag"}
    }
  end

  def step(:graph) do
    %Step{
      name: "graph",
      checks: "names only exports and the framework's api.snapshot",
      command: "gatehouse.graph --check",
      run: task("gatehouse.graph", ["--check"]),
      needs: [@compile_step],
      fix: {:edit, "the reference above: name an export, or list it in the context declaration"}
    }
  end

  def step(:"test.affected") do
    %Step{
      name: "test.affected",
      checks: "the tests whose closure the diff reaches, and every unpassed test",
      command: "gatehouse.affected",
      run: task("gatehouse.affected"),
      needs: [@compile_step],
      fix: {:edit, "the failing test above"}
    }
  end

  def step(:doc_rules) do
    %Step{
      name: "doc_rules",
      checks: "every rule in the agent docs cites a check",
      command: "gatehouse.doc_rules",
      run: task("gatehouse.doc_rules"),
      fix: {:edit, "the rule above: cite the check that holds it, or reword it as advice"}
    }
  end

  def step(:codemap) do
    %Step{
      name: "codemap",
      checks:
        "the codemap's tables generate from the packages and contexts into `_build/docs/` (`testing/FR-301`)",
      command: "gatehouse.codemap",
      run: task("gatehouse.codemap"),
      fix: {:edit, "the `mix.exs` or `@moduledoc` the error above names"}
    }
  end

  def step(:deps_own) do
    %Step{
      name: "deps_own",
      tier: :cheap,
      checks: "`deps` is this checkout's own and matches its `mix.lock` (`testing/FR-1024`)",
      command: "Gatehouse.DepsOwn.main/1",
      run: fn _argv -> Gatehouse.DepsOwn.main(Gatehouse.Config.root()) end,
      load: :steady,
      tree: "reads `deps`, which no tracked file names",
      inputs: fn -> nil end,
      fix: {:command, "the command each finding above names"}
    }
  end

  def step(:generated) do
    %Step{
      name: "generated",
      checks:
        "each generated file the diff touches is what its `generated:` writer writes (`testing/FR-1007`)",
      command: "Gatehouse.Generated.main/2",
      run: fn _argv -> Gatehouse.Generated.main(Gatehouse.Config.root()) end,
      fix: {:edit, "run the writer above and commit what it writes"}
    }
  end

  def step(:"generated.heavy") do
    %Step{} = generated = step(:generated)

    %Step{
      generated
      | name: "generated.heavy",
        checks:
          "each generated file the diff touches whose writer needs Docker or the network is what it writes (`testing/FR-1007`)",
        run: fn _argv -> Gatehouse.Generated.main(Gatehouse.Config.root(), heavy: true) end
    }
  end

  def step(:complexity) do
    %Step{
      name: "complexity",
      tier: :cheap,
      checks:
        "each package's size, config reads and lone behaviours under their ceilings; overflow is reported",
      command: "gatehouse.complexity",
      check: Gatehouse.Complexity,
      run: task("gatehouse.complexity"),
      warns: :report,
      fix:
        {:edit,
         "the files above only if you want a measure lower; `mix gatehouse.complexity --write` lowers rows"}
    }
  end

  def step(:deprecations) do
    %Step{
      name: "deprecations",
      checks:
        "deprecations past their removal date, or with none, are reported (`testing/FR-300`)",
      command: "gatehouse.deprecations",
      run: task("gatehouse.deprecations"),
      fix: {:edit, "remove the deprecated function above, or give its message a removal date"}
    }
  end

  def step(:"deps.audit") do
    %Step{
      name: "deps.audit",
      checks:
        "every retired package or advisory in a tracked mix.lock outside deps.accepted is reported, never blocking",
      command: "gatehouse.deps_audit",
      run: task("gatehouse.deps_audit"),
      guards: :security,
      warns: :report,
      fix:
        {:edit,
         "give the deps.accepted row above a package and a reason; an advisory is updated when convenient with the writer it names"}
    }
  end

  def step(:registries) do
    %Step{
      name: "registries",
      checks:
        "every declared queue, config key, env var and test subject is used, and every used one declared",
      command: "gatehouse.registries",
      run: task("gatehouse.registries"),
      load: :steady,
      fix:
        {:edit,
         "the declaration or use above: delete the dead one or declare the missing one; `mix gatehouse.registries --write` drops stale baseline rows"}
    }
  end

  def step(:connection) do
    %Step{
      name: "connection",
      checks:
        "framework keys the product's config sets stay under their ceiling (`platform/FR-089`)",
      command: "gatehouse.connection --ceiling #{@connection_ceiling}",
      run: task("gatehouse.connection", ["--ceiling", @connection_ceiling]),
      fix:
        {:edit,
         "let the package's default or the product definition hold the value, " <>
           "or commit the lower count it prints to #{@connection_ceiling}"}
    }
  end

  def step(:tier) do
    %Step{
      name: "tier",
      checks:
        "internal framework modules the product names stay under their ceiling (`testing/FR-293`), and no product module or file copies the platform (`platform/FR-264`)",
      command: "gatehouse.tier --ceiling #{@tier_ceiling}",
      run: task("gatehouse.tier", ["--ceiling", @tier_ceiling]),
      fix:
        {:edit,
         "name a public framework module instead of the one above, or commit the lower count it prints to #{@tier_ceiling}; " <>
           "a copy above: contribute to the extension point `mix gatehouse.tier --points` lists"}
    }
  end

  def step(:ash_codegen) do
    %Step{
      name: "ash_codegen",
      checks:
        "touched projects' snapshots and migrations match their resources (`platform/FR-047`)",
      command: "ash.codegen --check, per project",
      scope: "ash_codegen",
      run: fn argv -> Gatehouse.AshCodegen.run(argv) end,
      needs: [@compile_step],
      fix:
        {:edit,
         "the resource above, or run `mix ash.codegen <name>` with the project's domains and paths"}
    }
  end

  def step(:sobelow) do
    %Step{
      name: "sobelow",
      checks: "security findings at medium confidence or above",
      command: "mix sobelow --format json, in each project, against its .sobelow-skips.tsv",
      run: fn argv -> Gatehouse.Sobelow.run(argv) end,
      plan: &Gatehouse.Sobelow.plan/1,
      guards: :security,
      fix:
        {:edit,
         "the finding above; a reviewed false positive gets a row with a reason in its project's .sobelow-skips.tsv"}
    }
  end

  def step(:source_rules) do
    %Step{
      name: "source_rules",
      checks: "the rules about source text (`testing/FR-026`)",
      command: "Gatehouse.SourceRules.run/1",
      run: fn _argv -> Gatehouse.SourceRules.run() end,
      inputs: &Gatehouse.Base.inputs/0,
      actor: true,
      guards: :security,
      needs: if(Gatehouse.SourceRules.built?(), do: [], else: [@compile_step]),
      load: :steady,
      fix: {:edit, "each file:line above, or permit it in its rule"}
    }
  end

  def step(:text) do
    %{
      step({:text, Gatehouse.Text})
      | after: [],
        tree: "judges every text file git lists, so any file can change its verdict",
        fix:
          {:edit,
           "each file:line above in English, or its words in translation data; a `text: [allow:]` entry is a person's: an agent adds it only on a person's explicit word, staged and committed by `mix gatehouse.instruct --covers .gatehouse.exs --words TEXT`"}
    }
  end

  def step(:doc_links) do
    %Step{
      name: "doc_links",
      tier: :cheap,
      checks:
        "every relative link and anchor in the agent docs resolves (`verification/FR-1081`)",
      command: "gatehouse.step doc_links",
      scope: "doc_links",
      check: Gatehouse.DocLinks,
      run: fn argv -> Gatehouse.DocLinks.run(Gatehouse.Config.root(), argv) end,
      after: [],
      fix: {:edit, "each file:line above: retarget the link, or drop the sentence"}
    }
  end

  def step(:prompt_names) do
    %{
      step({:prompt_names, Gatehouse.PromptNames})
      | fix:
          {:edit,
           "each file:line above: name a task or path that exists; a `prompt_names: [allow:]` entry is a person's: an agent adds it only on a person's explicit word, staged and committed by `mix gatehouse.instruct --covers .gatehouse.exs --words TEXT`"}
    }
  end

  def step(:rule_checks) do
    %{
      step({:rule_checks, Gatehouse.RuleChecks})
      | checks:
          "each rule line of the usage rules and skills names a check that exists, or a reason (`verification/FR-1253`)",
        command: "gatehouse.rule_checks",
        fix:
          {:edit,
           "each file:line above: end the rule with `(check: NAME)` or `(advisory: REASON)`; `mix gatehouse.rule_checks --write` lowers a row"}
    }
  end

  def step(:doctests) do
    %{
      step({:doctests, Gatehouse.Doctests})
      | checks:
          "each doctest runs pure functions, and each module with `iex>` examples is run by one (`verification/FR-1251`)",
        needs: [@compile_step],
        fix:
          {:edit,
           "the doctest or module above: test the impure function in a test, or add the `doctest` line"}
    }
  end

  def step(:dsl_examples) do
    %{
      step({:dsl_examples, Gatehouse.DslExamples})
      | checks:
          "each section and entity of a public Spark extension carries an example (`verification/FR-1249`)",
        needs: [@compile_step],
        fix: {:edit, "the section or entity above: give its definition `examples:`"}
    }
  end

  def step(:dsl_rules) do
    %{
      step({:dsl_rules, Gatehouse.DslRules})
      | checks:
          "each DSL package's usage rules hold the part its extensions' docs write (`verification/FR-1250`)",
        needs: [@compile_step],
        fix: {:run, "mix gatehouse.dsl_rules --write"}
    }
  end

  def step(:readonly) do
    %Step{
      name: "readonly",
      tier: :cheap,
      checks: "an agent's diff leaves the `readonly:` paths alone (`verification/FR-1003`)",
      command: "Gatehouse.Readonly.run/1",
      run: fn _argv -> Gatehouse.Readonly.run(Gatehouse.Config.root()) end,
      load: :steady,
      actor: true,
      guards: :security,
      fix:
        {:edit,
         "nothing under the path above: undo the change. An approved change's contract changes only by `mix gatehouse.openspec.approve CHANGE --commit`, which an agent runs only on the person's explicit word in the conversation; anything else, ask a person"}
    }
  end

  def step(:settings) do
    %Step{
      name: "settings",
      tier: :cheap,
      checks:
        "the `.gatehouse.exs` the diff changes loads with the running code and each extension's validation (`gates/FR-2001`)",
      command: "Gatehouse.Config.check/1",
      paths: [".gatehouse.exs"],
      needs: [@compile_step],
      run: fn _argv -> Gatehouse.Config.check(Gatehouse.Config.root()) end,
      fix: {:edit, "the setting of .gatehouse.exs the message above refuses"}
    }
  end

  def step(:migrations) do
    %Step{
      name: "migrations",
      checks:
        "the migration chain builds on an empty database when the diff touches a migration or a resource snapshot (`coding-loop/FR-10242`)",
      command: "Gatehouse.Migrations.run/2",
      paths: Gatehouse.Migrations.paths(),
      needs: [@compile_step],
      run: fn _argv ->
        Gatehouse.Migrations.run(Gatehouse.Config.root(), Gatehouse.Gates.changed())
      end,
      fix: {:edit, "the migration the message above names"}
    }
  end

  def step(:template_lock) do
    %Step{
      name: "template_lock",
      tier: :cheap,
      checks:
        "the product's mix.lock and deps/lagrange's pin the same ash and boundary the test template compiles (`testing/FR-078`)",
      command: "Gatehouse.TemplateLock.run/1",
      paths: ["mix.lock", "deps/lagrange/mix.lock"],
      run: fn _argv -> Gatehouse.TemplateLock.run(Gatehouse.Config.root()) end,
      fix: {:edit, "the `mix deps.update` or the pin move the line above names"}
    }
  end

  def step(:domain_boundaries) do
    %Step{
      name: "domain_boundaries",
      tier: :cheap,
      checks:
        "each Ash domain declares its boundary under the boundary compiler, and no relationship names a resource another domain does not export (`verification/FR-1252`)",
      command: "Gatehouse.DomainBoundaries.run/1",
      run: fn _argv -> Gatehouse.DomainBoundaries.run(Gatehouse.Config.root()) end,
      fix:
        {:edit,
         "the domain above: `use Boundary, top_level?: true, exports: [...]`, or its path and a reason in the `boundary:` exemptions file"}
    }
  end

  def step(:alias_check) do
    %Step{
      name: "alias_check",
      tier: :cheap,
      checks: "a pre-push gate's mix alias records its pass (`testing/FR-1286`)",
      command: "Gatehouse.AliasCheck.run/1",
      paths: ["mix.exs"],
      run: fn _argv -> Gatehouse.AliasCheck.run(Mix.Project.config()) end,
      load: :steady,
      after: [],
      fix: {:edit, "the alias above in mix.exs: end its list with `gatehouse.passed.record GATE`"}
    }
  end

  def step(:ceilings) do
    %{
      step({:ceilings, Gatehouse.Ceilings})
      | guards: :security,
        after: [],
        tree:
          "judges the commits of base..HEAD and who authored them, which no tracked path names",
        fix:
          {:edit,
           "the ceiling above: its base value, or a person runs `mix gatehouse.ceiling.raise NAME VALUE --reason TEXT`"}
    }
  end

  def step(:retired_helpers) do
    %{
      step({:retired_helpers, Gatehouse.Tests.RetiredHelpers})
      | paths: [".gatehouse.exs", "retired_helpers.ceiling", "test/**/*.{ex,exs}"],
        actor: false,
        fix:
          {:edit,
           "the test above: call the replacement it names, or write the row value it names in retired_helpers.ceiling (`testing/FR-1838`)"}
    }
  end

  def step(:time_budget) do
    %Step{
      name: "time_budget",
      checks:
        "each test file the diff selects stays under its time.ceiling row by a fifth, rerun alone once; refused at hand-back in enforcing mode (`testing/FR-1103`)",
      command: "Gatehouse.Tests.TimeBudget.step/2",
      run: fn argv -> Gatehouse.Tests.TimeBudget.step(Gatehouse.Config.root(), argv) end,
      tree:
        "reads the durations store under the git directory and the diff against the base, which no tracked path names",
      fix: {:edit, Gatehouse.Refusal.fix("time_budget.slower")}
    }
  end

  def step(:test_integrity) do
    %Step{
      name: "test_integrity",
      checks:
        "an agent's diff keeps its tests' assertions and changes a test with its code (`verification/FR-1002`)",
      command: "Gatehouse.SourceRules.TestIntegrity.run/1",
      run: fn _argv -> Gatehouse.SourceRules.TestIntegrity.run(Gatehouse.Config.root()) end,
      actor: true,
      guards: :security,
      fix:
        {:edit,
         "the test above: put its assertions back, or change the code it covers; a deliberate rewrite is a person's word, recorded by `mix gatehouse.instruct --covers PATHS --words TEXT`"}
    }
  end

  def step(:usage_rules) do
    %Step{
      name: "usage_rules",
      checks: "the generated skills match the usage rules they come from (`verification/FR-990`)",
      command: "usage_rules.sync --check",
      paths: ["mix.{exs,lock}", ".claude/skills/**"],
      run: fn _argv -> Gatehouse.UsageRules.check() end,
      needs: [@compile_step],
      fix: {:run, "mix usage_rules.sync --yes"}
    }
  end

  def step(:dead_paths) do
    %{
      step({:dead_paths, Gatehouse.DeadPaths})
      | after: [],
        fix: {:edit, "the entry in the gate's configuration"}
    }
  end

  def step(:shebang_mode) do
    %Step{
      name: "shebang_mode",
      tier: :cheap,
      checks:
        "a tracked file that starts with `#!` is committed at mode 100755 (`testing/FR-1237`)",
      command: "Gatehouse.ShebangMode.run/1",
      run: fn _argv -> Gatehouse.ShebangMode.run(Gatehouse.Config.root()) end,
      load: :steady,
      after: [],
      fix: {:edit, "each file above: run the `git update-index --chmod=+x` command it names"}
    }
  end

  def step(:shellcheck) do
    %Step{
      name: "shellcheck",
      checks: "shell scripts pass shellcheck at warning severity (`testing/FR-1133`)",
      command: "shellcheck -S warning -x -f gcc, on the changed scripts or every tracked one",
      scope: "shellcheck",
      run: fn argv -> Gatehouse.Shellcheck.run(Gatehouse.Config.root(), argv) end,
      after: [],
      fix: {:edit, "each file:line shellcheck printed above"}
    }
  end

  def step(:upstream_pins) do
    %{
      step({:upstream_pins, Gatehouse.UpstreamPins})
      | fix:
          {:edit,
           "the override above: drop it to follow the upstream, or name the reason in a comment above it"}
    }
  end

  def step({name, {:mix, [task_name | args] = argv}, opts})
      when is_binary(task_name) and task_name != "" and is_list(args) and is_list(opts) do
    unless Enum.all?(args, &is_binary/1),
      do: raise(ArgumentError, "gates: #{name} needs string arguments for #{task_name}")

    if Enum.any?([:name, :run, :check, :command], &Keyword.has_key?(opts, &1)),
      do: raise(ArgumentError, "gates: #{name} cannot override its Mix step identity or runner")

    command = Enum.join(argv, " ")
    defaults = [actor: true, checks: command, fix: {:edit, "the findings of mix #{task_name}"}]
    fixed = [name: to_string(name), command: command, run: task(task_name, args)]
    struct!(Step, Keyword.merge(defaults, opts) |> Keyword.merge(fixed))
  end

  def step({name, check}) when is_atom(check) do
    %Step{
      name: to_string(name),
      check: check,
      checks: summary(check),
      run: fn _argv -> run_check(name, check) end,
      needs: if(Code.ensure_loaded?(check), do: [], else: [@compile_step]),
      # A check of `gates:` may hold others that read the actor
      # (`Gatehouse.OpenSpec`), so its key holds it (`testing/FR-1343`).
      actor: true,
      fix: {:edit, "each file:line above"}
    }
  end

  def step(%Step{} = step), do: step

  def step(other), do: raise(ArgumentError, "gates: unknown step #{inspect(other)}")

  defp run_check(name, check) do
    case Gatehouse.Gates.run_check(check, Gatehouse.Config.root()) do
      {:ok, ""} ->
        Mix.shell().info("#{name}: clean")

      {:ok, text} ->
        Mix.shell().info([:yellow, "#{name}: reported\n", text])
        {:warned, text}

      {:failed, text} ->
        {:error, "#{name}:\n" <> text}
    end
  end

  defp summary(check) do
    with {:docs_v1, _, _, _, %{"en" => doc}, _, _} <- Code.fetch_docs(check),
         [line | _] <- String.split(doc, "\n", trim: true) do
      String.trim_trailing(line, ".")
    else
      _ -> inspect(check)
    end
  end

  defp subprocess(name, args, before \\ [], env \\ []) do
    {output, status} =
      Gatehouse.Child.cmd("mix", before ++ [name | args],
        cd: Gatehouse.Config.root(),
        env: [{"MIX_ENV", to_string(Mix.env())} | env]
      )

    Mix.shell().info(String.trim_trailing(output))
    if status != 0, do: Mix.raise("mix #{name} exited #{status}")
  end

  @doc """
  A step's run: Mix task `name` with `args` and the step's argv, run again on
  every call. A task Mix runs once per umbrella child runs as a child process,
  so Mix's `File.cd!` stays out of the gate's VM (`testing/FR-1400`); the VM
  then counts it as run, so a later step's own `Mix.Task.run/2` of it is a
  no-op there, and loads the project's apps and deps from the build, never
  an app the build still holds but the project no longer has. Credo runs as a
  child process too, on at most #{@credo_schedulers} schedulers under the same ceiling: its
  workers, and their memory, grow with the schedulers, and beside the tables the
  compile left in the gate's VM they pass its ceiling (`verification/FR-10636`).
  """
  @spec task(String.t(), [String.t()]) :: (list() -> term())
  def task(name, args \\ []) do
    fn argv ->
      cond do
        name == "credo" ->
          schedulers = min(@credo_schedulers, System.schedulers_online())

          subprocess(
            name,
            args ++ argv,
            ["do", "eval", "--no-compile", "Gatehouse.Ceiling.start()", "+"],
            [{"ERL_AFLAGS", Gatehouse.Budget.vm_flags(setting: schedulers)}]
          )

        recursive?(name, Mix.Project.config()) ->
          subprocess(name, args ++ argv)
          Code.prepend_paths(project_ebins())
          project = Mix.Project.get()

          for ran <- [name | Map.get(@runs, name, [])],
              do: Mix.TasksServer.put({:task, ran, project})

        true ->
          Mix.Task.rerun(name, args ++ argv)
      end
    end
  end

  defp project_ebins do
    build = Mix.Project.build_path()
    apps = Map.keys(Mix.Project.deps_paths()) ++ Map.keys(Mix.Project.apps_paths() || %{})

    for app <- Enum.uniq(apps),
        ebin = Path.join([build, "lib", Atom.to_string(app), "ebin"]),
        File.dir?(ebin),
        do: ebin
  end

  @doc false
  @spec recursive?(String.t(), keyword()) :: boolean()
  def recursive?(name, config) do
    config[:apps_path] != nil and Enum.any?([name | Map.get(@runs, name, [])], &recursive_task?/1)
  end

  defp recursive_task?(name) do
    case Mix.Task.get(name) do
      nil -> false
      module -> Mix.Task.recursive(module)
    end
  end
end
