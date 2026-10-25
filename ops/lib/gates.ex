defmodule Ops.Gates do
  @moduledoc """
  Axonn's gate lists for `Gatehouse.Gates`: the steps of `precommit`,
  `prepush` and `openspec.check` as data, and the fixes `mix fix` runs
  (`verification/FR-044`, `FR-045`, `FR-046`).
  """

  @behaviour Gatehouse.Gate

  alias Gatehouse.Step

  @root Path.expand("../..", __DIR__)
  @compile_step "compile"

  @doc "The repository root."
  def root, do: @root

  @impl true
  def steps(gate), do: list(gate)

  @impl true
  def tables do
    [
      {:precommit, :steps, "`mix precommit`"},
      {:prepush, :steps, "`mix prepush`"},
      {:openspec_check, :checks, "`mix openspec.check`"},
      {:nightly, :steps, "`mix gatehouse.run nightly`"},
      {:live, :steps, "`mix gatehouse.run live`"}
    ]
  end

  @impl true
  def wrap(:prepush, run) do
    System.put_env("AXONN_PREPUSH", "1")
    run.()
  end

  def wrap(_gate, run), do: run.()

  @impl true
  def fixes(argv) do
    repoint()
    lower_hygiene()
    write_tier_table()
    if "--golden" in argv, do: golden()
  end

  @doc "The steps of a gate list, in run order."
  @spec list(:precommit | :prepush | :openspec_check | :nightly | :live) :: [Step.t()]
  def list(:precommit) do
    checks()
    |> Enum.reject(&(&1.name in ["packages compile alone", "layers"]))
  end

  def list(:prepush) do
    [compile | rest] = checks()

    static =
      [compile | rest] ++
        [
          step("openspec.check", "every OpenSpec and docs process check",
            run: task("openspec.check"),
            needs: [@compile_step],
            fix: {:edit, "what the Fix: line under each failing check above names"}
          ),
          step("sandbox.prewarm_audit", "template, root and npm locks against advisories",
            run: &lock_audit/1,
            guards: :security,
            needs: [@compile_step],
            fix: {:edit, "the advisory above: bump its lock in range"}
          ),
          step("sobelow", "security findings at medium confidence or above",
            command: "cmd --app axonn mix sobelow --skip --exit medium",
            run: task("cmd", ~w(--app axonn mix sobelow --skip --exit medium)),
            guards: :security,
            fix:
              {:edit,
               "the finding above; a reviewed false positive gets a row in apps/axonn/SOBELOW-SKIPS.md and its fingerprint in apps/axonn/.sobelow-skips"}
          )
        ]

    checked = Enum.map(static, & &1.name)

    repeat_fix =
      {:edit, "the test above: rerun it with the seed shown and remove the order it depends on"}

    lane_fix = {:edit, "the failing test in the lane log above"}
    suites = ["test_system", "affected_platform", "affected_product"]

    tests =
      for step <- [
            step("test_system", "the gate tooling's own tests",
              run: fn _argv -> test_system() end,
              fix: {:edit, "the failing test above"}
            ),
            step(
              "affected_platform",
              "other unpassed tests, graders and due tiers (`testing/FR-003`)",
              command: "test.affected",
              run: affected("platform"),
              guards: :isolation,
              fix: lane_fix
            ),
            step(
              "affected_product",
              "unpassed product tests (`testing/FR-003`)",
              command: "test.affected --part product",
              run: affected("product"),
              guards: :isolation,
              fix: lane_fix
            ),
            step(
              "package_repeat",
              "a changed package's suite gives the same outcome under 3 seeds (`testing/FR-009`)",
              run: fn _argv -> package_repeat(3) end,
              after: suites,
              fix: repeat_fix
            ),
            step(
              "product_repeat",
              "the product test files this push changed give the same outcome under 3 seeds (`testing/FR-015`)",
              run: fn _argv -> product_repeat(3) end,
              after: suites,
              fix: repeat_fix
            )
          ],
          do: %{step | needs: checked, after: step.after || []}

    static ++
      tests ++
      [
        step("test.quarantine", "the quarantined tests (report)",
          run: task("test.quarantine"),
          needs: checked,
          after: Enum.map(tests, & &1.name),
          fix: lane_fix
        )
      ]
  end

  def list(:nightly) do
    [
      step("test.properties", "every property at the nightly run count (`verification/FR-019`)",
        run: task("test.properties"),
        fix: {:edit, "the property above: rerun it with the seed shown"}
      )
    ]
  end

  def list(:live) do
    [
      step("test.live", "the tests that call the real agent CLI",
        run: task("test.live"),
        fix: {:edit, "the failing test in the lane log above"}
      )
    ]
  end

  def list(:openspec_check) do
    [
      spec_check("change shape", Gatehouse.OpenSpec.ChangeShape,
        fix:
          {:edit,
           "each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/"}
      ),
      axonn_check("consumers", [Axonn, OpenspecCheck, Consumers],
        fix:
          {:edit,
           "each draft printed above: a `level:` in .openspec.yaml, and at `level: platform` a `## Consumers` section in proposal.md (two consumers, the first a path that exists, `Cost:` and `Escape hatch:`), or `one (incubating)`"}
      ),
      spec_check("openspec validate", Gatehouse.OpenSpec.Validity,
        fix: {:edit, "the change file and line `openspec validate --all` printed above"}
      ),
      spec_check("openspec.ids.check", Gatehouse.OpenSpec.Ids,
        fix:
          {:edit,
           "the colliding id printed above in the open change; `mix openspec.id.next` gives a free one"}
      ),
      spec_check("openspec.status.check", Gatehouse.OpenSpec.Status,
        fix:
          {:edit, "each change printed above: its status in tasks.md must match its ticked tasks"}
      ),
      axonn_check("openspec.evidence --check", [Mix, Tasks, Openspec, Evidence],
        fix:
          {:edit,
           "each tasks.md line printed above: a Fault-injection and Caught-by pair, a mutate record, or `{no-behavior: reason}`"}
      ),
      axonn_check("openspec.hygiene --check", [Mix, Tasks, Openspec, Hygiene],
        fix: {:run, "mix openspec.hygiene"}
      ),
      axonn_check("mutants.check", [Mix, Tasks, Mutants, Check],
        fix:
          {:edit,
           "each record printed above: rerun its `mix mutate --record` or kill the surviving mutant"}
      ),
      spec_check("contract test location", Gatehouse.OpenSpec.ContractTestLocation,
        fix: {:edit, "each contract test printed above: move it to the path it names"}
      ),
      axonn_check("change files", [Axonn, OpenspecCheck, ChangeFiles],
        fix:
          {:edit, "each file printed above: delete it, or move it under contract/ or evidence/"}
      ),
      spec_check("pending graders", Gatehouse.OpenSpec.PendingGraders,
        fix:
          {:edit,
           "each grader printed above: name an unticked task of its change in `pending:`, or drop the tag"}
      ),
      spec_check("scenario links", Gatehouse.OpenSpec.ScenarioLinks,
        fix:
          {:edit,
           "each finding printed above: key a test by the scenario id, or fix the key's module or function; an unlinked scenario may take a row in ops/baselines/unlinked_scenarios.baseline"}
      ),
      spec_check("spec bytes", Gatehouse.OpenSpec.SpecBytes,
        fix:
          {:edit,
           "each spec printed above only if you want it shorter; `mix gatehouse.openspec.bytes --write` lowers rows"}
      ),
      spec_check("archive index", Gatehouse.OpenSpec.ArchiveIndex,
        fix: {:run, "mix gatehouse.openspec.archive_index --write"}
      ),
      spec_check("archive binaries", Gatehouse.OpenSpec.ArchiveBinaries,
        fix:
          {:edit,
           "each file printed above: record it in its change's evidence/README.md with the revision that holds it, then delete it"}
      ),
      spec_check("obligation lock", Gatehouse.OpenSpec.ObligationLock,
        fix:
          {:edit,
           "each requirement printed above: restore its obligation, or run `mix gatehouse.openspec.lock --write` in the same commit when the change means it"}
      ),
      spec_check("spec refs", Gatehouse.OpenSpec.SpecRefs,
        fix:
          {:edit,
           "each ref printed above: point it at the module or file that exists now, or drop it; a name absent on purpose takes a row in ops/baselines/spec_refs.baseline"}
      ),
      %Step{
        name: "docs.refs",
        run: task("docs.refs"),
        fix: {:edit, "each doc line printed above: point the reference at code that exists"}
      },
      %Step{
        name: "docs.links",
        run: task("docs.links"),
        fix:
          {:edit, "each doc line printed above: point the link at a file and anchor that exist"}
      },
      spec_check("archived scenarios promoted", Gatehouse.OpenSpec.ArchivedScenarios,
        fix:
          {:edit,
           "each finding above: `mix fix` for a rename, else a row in openspec/promoted.tsv"}
      ),
      axonn_check("tier table", [Axonn, OpenspecCheck, TierTable],
        fix: {:run, "mix openspec.check --write-tier-table"}
      ),
      axonn_check("debugging doc", [Axonn, OpenspecCheck, DebuggingDoc],
        fix: {:edit, "docs/agents/debugging.md where it no longer matches the code printed above"}
      ),
      %Step{
        name: "gates.check",
        run: task("gates.check"),
        fix: {:run, "mix gates.check --write"}
      },
      %Step{
        name: "docs.rules",
        run: task("docs.rules"),
        fix:
          {:edit,
           "each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)`"}
      },
      spec_check("bookkeeping.attributes", Gatehouse.Bookkeeping.Attributes,
        fix:
          {:edit,
           "`.gitattributes`: give each file printed above the `merge=bookkeeping` attribute"}
      )
    ]
  end

  defp spec_check(name, check, fix: fix) do
    %Step{
      name: name,
      fix: fix,
      run: fn _argv ->
        case Gatehouse.Gates.run_check(check, Gatehouse.Config.root()) do
          {:ok, ""} -> :ok
          {:ok, text} -> Mix.shell().info([:yellow, "#{name}: reported\n", text])
          {:failed, text} -> {:error, text}
        end
      end
    }
  end

  defp axonn_check(name, parts, fix: fix) do
    module = Module.concat(parts)
    %Step{name: name, fix: fix, run: fn _argv -> module.check(Gatehouse.OpenSpec.Tree.load()) end}
  end

  defp checks do
    [
      step(@compile_step, "compiles with warnings as errors",
        command: "compile --warnings-as-errors",
        run: task("compile", ["--warnings-as-errors"]),
        fix: {:edit, "the file and line the compiler above"}
      ),
      step(
        "packages compile alone",
        "kernel packages and the starter product compile alone (`agents/FR-440`, `platform/FR-004`, `platform/FR-065`)",
        run: fn _argv -> packages_compile_alone() end,
        fix: {:edit, "the package file and line the compiler above"}
      ),
      step("deps.unlock", "no unused entry in mix.lock",
        command: "deps.unlock --check-unused",
        run: task("deps.unlock", ["--check-unused"]),
        fix: {:run, "mix deps.unlock --unused"}
      ),
      step("format", "the formatter would change nothing",
        command: "format --check-formatted",
        scope: "format",
        run: fn argv -> Mix.Task.run("format", ["--check-formatted" | argv]) end,
        fix: {:run, "mix format"}
      ),
      step("assets.stale", "built bundles are newer than their sources",
        command: "axonn_web.assets.stale",
        paths: [
          "apps/axonn_web/assets/**",
          "apps/axonn_web/priv/static/**",
          "config/**",
          "packages/canvas-editor/**"
        ],
        run: task("axonn_web.assets.stale"),
        needs: [@compile_step],
        fix:
          {:run, "cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build"}
      ),
      step("vendor_tailwind", "the vendored Tailwind build matches `config :tailwind`",
        command: "design.vendor_tailwind --check",
        paths: [
          "config/**",
          "apps/axonn/priv/design/vendor/**",
          "mix.lock",
          "apps/axonn/lib/axonn/design/{vendored_tailwind,skills/output_contract}.ex"
        ],
        run: task("design.vendor_tailwind", ["--check"]),
        needs: [@compile_step],
        fix: {:run, "cd apps/axonn && mix design.vendor_tailwind"}
      ),
      step("design.lint", "design-system rules; the studio and kit ceilings are reported",
        paths: ["apps/axonn_web/**"],
        run: task("design.lint"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above; a ceiling overflow is reported and needs no edit"}
      ),
      step("lint.comments", "comments state what is true now, never history",
        scope: "lint.comments",
        run: task("lint.comments"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above: delete the comment or say what is true now"}
      ),
      step("lint.template_comments", "base-template comments speak about the application",
        paths: [
          "packages/axonn_gen/priv/base/**",
          "apps/axonn/priv/scaffold/AGENTS.md.eex",
          "apps/axonn/dev/mix_tasks/lint.template_comments.ex"
        ],
        run: task("lint.template_comments"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above: rewrite as a one-line rule, or delete it"}
      ),
      step("gettext", "the gettext catalogue holds every msgid (`studio/FR-189`)",
        command: "gettext.extract --check-up-to-date",
        scope: "gettext",
        run: fn _argv -> gettext_extracted() end,
        needs: [@compile_step],
        fix: {:run, "cd apps/axonn_web && mix gettext.extract --merge"}
      ),
      step("canvas_editor", "the editor engine's own node tests",
        command: "node --test",
        paths: ["packages/canvas-editor/**"],
        run: fn _argv -> canvas_editor_tests() end,
        fix: {:edit, "the failing test above, under packages/canvas-editor/"}
      ),
      step(
        "source_rules",
        "the rules about source text (`testing/FR-026`)",
        paths: [
          "{apps,packages}/*/{lib,test}/**",
          "{apps,packages}/*/test.ceiling",
          "apps/*/{dev,assets/js}/**",
          "apps/axonn/priv/design/frontend_design/**",
          "apps/axonn/test/axonn/engine/event_kind_test.exs",
          "ops/baselines/engine_product_words.tsv",
          "ops/lib/gates/source_rules**",
          "ops/lib/domain_graph.ex",
          "**/*.sh"
        ],
        run: fn _argv -> source_rules() end,
        guards: :security,
        needs: [@compile_step],
        fix: {:edit, "each file:line above, or permit it in its rule"}
      ),
      step("shellcheck", "shell scripts pass shellcheck at warning severity",
        command: "ops/scripts/shellcheck.sh",
        scope: "shellcheck",
        run: fn argv -> shellcheck(argv) end,
        fix: {:edit, "each file:line shellcheck printed above"}
      ),
      step("ansible_lint", "the Ansible tree passes ansible-lint, production profile",
        command: "ops/scripts/ansible-lint.sh",
        paths: ["ops/ansible/**", "ops/scripts/ansible-lint.sh"],
        run: fn _argv -> ansible_lint() end,
        fix: {:edit, "each file:line above"}
      ),
      step(
        "skill_budget",
        "model-invoked skill descriptions stay within #{Ops.SkillBudget.Check.ceiling()} words; the router names every typed skill",
        paths: [".claude/skills/**", "ops/lib/checks.ex"],
        run: fn _argv -> check(Ops.SkillBudget.Check) end,
        fix:
          {:edit,
           "the skill above: shorten its description, set `disable-model-invocation: true`, or route it in .claude/skills/axonn/SKILL.md"}
      ),
      step(
        "package_tests",
        "a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`)",
        scope: "package_tests",
        run: fn argv -> package_tests(argv) end,
        fix: {:edit, "each file:line above; a reported ceiling overflow needs no edit"}
      ),
      step(
        "product_tests",
        "framework form, keyed, sync reason; a test.ceiling overflow is reported (`testing/FR-011`..`FR-015`)",
        scope: "product_tests",
        run: fn argv -> product_tests(argv) end,
        fix: {:edit, "each file:line above; a reported ceiling overflow needs no edit"}
      ),
      step(
        "quarantine",
        "quarantine tags are owned and dated; the cap is reported (`testing/FR-050`)",
        run: fn _argv -> quarantine() end,
        fix: {:edit, "fix the test above, drop its tag"}
      ),
      step(
        "flow_steps",
        "every step name a flow held still resolves (`agents/FR-544`)",
        run: fn argv -> Mix.Task.rerun("axonn.engine.flow_steps", argv) end,
        fix: {:edit, "add the `was:` or `retire` the report names"}
      ),
      step(
        "gate_answers",
        "test gate answers are declared, via the kit (`testing/FR-034`)",
        scope: "gate_answers",
        run: fn argv -> gate_answers(argv) end,
        fix: {:edit, "each file:line above: a declared action, `refuses: true` or answer/3"}
      ),
      step(
        "test_put_env",
        "a test declares its config and OS env, never `put_env` (`testing/FR-039`, `FR-049`)",
        scope: "test_put_env",
        run: fn argv -> test_put_env(argv) end,
        fix:
          {:edit,
           "each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1"}
      ),
      step(
        "journey_acts",
        "a smoke journey holds an act that needs a browser, and each client hook is named by one (`verification/FR-062`)",
        paths: [
          "apps/axonn_web/test/axonn_web/{browser,journeys}/**/*_test.exs",
          "apps/axonn_web/test/journey_hooks.uncovered",
          "apps/axonn_web/lib/**/*.ex",
          "packages/axonn_test_kit_web/lib/**/*.ex",
          "ops/lib/journey_acts.ex"
        ],
        run: fn argv -> journey_acts(argv) end,
        needs: [@compile_step],
        fix:
          {:edit,
           "the journey above: `needs: :browser` on the act that does, or `hooks: [...]` naming the hook"}
      ),
      step(
        "lint.examples",
        "a changed action has a companion or an untested reason (`verification/FR-009`)",
        scope: "lint.examples",
        run: task("lint.examples"),
        needs: [@compile_step],
        fix:
          {:edit,
           "the action above: add its `*_examples_test.exs` companion or an `untested` reason"}
      ),
      step(
        "lint.tautology",
        "no ensures or expect runs the action it checks (`verification/FR-006`)",
        paths: ["{apps,packages}/*/lib/**/*.ex", "apps/*/test/**/*_examples_test.exs"],
        run: task("lint.tautology"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above: compute the expected value without the action"}
      ),
      step(
        "domain_graph",
        "no forbidden context edge; an edge past its baseline is reported (`verification/FR-043`)",
        command: "ops.domain_graph --check",
        paths: [
          "{apps,packages}/*/lib/**",
          "ops/baselines/domain_graph.tsv",
          "ops/lib/domain_graph.ex",
          "ops/contexts.exs"
        ],
        run: fn _argv ->
          Mix.Task.rerun("ops.domain_graph", ["--check"])
        end,
        needs: [@compile_step],
        fix:
          {:edit,
           "the forbidden edge above: call the export; a reported edge is recorded with `--write-baseline --allow-raise`"}
      ),
      step(
        "reference_layers",
        "no relationship points to a higher layer (`platform/FR-032`)",
        command: "ops.reference_layers --check",
        paths: [
          "{apps,packages}/*/lib/**",
          "ops/contexts.exs",
          "ops/lib/reference_layers.ex",
          "ops/lib/mix/tasks/ops.reference_layers.ex"
        ],
        run: fn _argv ->
          Mix.Task.rerun("ops.reference_layers", ["--check"])
        end,
        needs: [@compile_step],
        fix: {:edit, "the relationship above: invert it, or hold the id as data"}
      ),
      step(
        "context_exports",
        "names only exports; a list off its ceiling is reported (`platform/FR-003`)",
        command: "ops.context_exports",
        paths: [
          "{apps,packages}/*/lib/**",
          "ops/contexts.exs",
          "ops/baselines/context_exports.tsv",
          "ops/lib/context_exports.ex",
          "ops/lib/mix/tasks/ops.context_exports.ex"
        ],
        run: fn _argv ->
          Mix.Task.rerun("ops.context_exports", [])
        end,
        needs: [@compile_step],
        fix: {:edit, "the reference above: name an export, or list it in ops/contexts.exs"}
      ),
      step(
        "layers",
        "wrong-way layer refs past the ceiling fail; new compile-time edges reported (`platform/FR-025`, `FR-046`, `FR-064`)",
        command: "ops.layers check",
        run: fn _argv ->
          Mix.Task.rerun("ops.layers", ["check"])
          Mix.Task.rerun("ops.compile_connected", [])
        end,
        needs: [@compile_step],
        fix: {:edit, "the reference above: name a lower layer's public module"}
      ),
      step(
        "boundary_opt_outs",
        "boundary opt-outs past an app's row are reported (`verification/FR-057`)",
        command: "gatehouse.boundary_opt_outs",
        paths: [
          "apps/*/lib/**/*.ex",
          "ops/baselines/boundary_opt_outs.tsv",
          "packages/gatehouse/lib/gatehouse/boundary_opt_outs.ex",
          "packages/gatehouse/lib/mix/tasks/gatehouse.boundary_opt_outs.ex"
        ],
        run: fn _argv ->
          Mix.Task.rerun("gatehouse.boundary_opt_outs", [])
        end,
        needs: [@compile_step],
        fix: {:edit, "the module above: declare its Boundary `deps:` and `exports:` instead"}
      ),
      step(
        "package_surface",
        "stale API/DSL docs fail; unused exports/options, data logic, env reads, kit calls reported (`platform/FR-040`..`FR-042`, `FR-061`, `FR-063`, `testing/FR-055`)",
        command: "package_surface",
        paths: ["packages/**", "apps/*/{lib,test,dev}/**/*.{ex,exs}", "ops/lib/kit_surface.ex"],
        run: fn _argv -> package_surface() end,
        fix: {:edit, "the export, option or read above: use, hide or delete it"}
      ),
      step(
        "rule_tests",
        "tests enforcing a declaration rule from outside are reported (`testing/FR-085`)",
        paths: [
          "{apps,packages}/*/test/**/*.exs",
          "apps/*/max_runs.ceiling",
          "ops/baselines/rule_tests.tsv",
          "packages/gatehouse/lib/gatehouse/tests/rule_tests.ex"
        ],
        run: fn _argv -> check(Gatehouse.Tests.RuleTests) end,
        fix:
          {:edit,
           "the rule above: move it into its DSL's verifier, or its row in ops/baselines/rule_tests.tsv"}
      ),
      step(
        "effects.check",
        "external calls and after-commit enqueues from a resource change past the allowance (`platform/FR-023`)",
        run: task("effects.check"),
        needs: [@compile_step],
        fix:
          {:edit,
           "each file:line above: declare it in the resource's `effects`; drop stale baseline lines"}
      ),
      step(
        "axonn.observability.check",
        "every metric name reads back to a declaration; ports go through their door (`observability/FR-002`)",
        run: task("axonn.observability.check"),
        needs: [@compile_step],
        fix:
          {:edit,
           "each name or file:line above: name a declared target, or call the port via `Binding.call/3`"}
      ),
      step(
        "lint.max_runs",
        "a bare `max_runs:` literal past its ceiling is reported (`verification/FR-019`)",
        paths: ["{apps,packages}/*/test/**/*.exs", "apps/*/max_runs.ceiling"],
        run: task("lint.max_runs"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above: drop the literal or state its reason in a comment"}
      ),
      step(
        "lint.untested_actions",
        "untested write actions stay within a ceiling (`testing/FR-077`)",
        paths: [
          "apps/*/lib/**/*.ex",
          "apps/*/test/**/*.{ex,exs}",
          "apps/axonn/untested_actions.ceiling"
        ],
        run: task("lint.untested_actions"),
        needs: [@compile_step],
        fix: {:edit, "each action above: test it"}
      ),
      step(
        "usage_rules",
        "the generated skills match the usage rules they come from (`verification/FR-055`)",
        command: "usage_rules.sync --check",
        paths: [
          "mix.{exs,lock}",
          "packages/*/usage-rules.md",
          "packages/*/usage-rules/**",
          "packages/*/lib/mix/tasks/**",
          ".claude/skills/**"
        ],
        run: fn _argv -> usage_rules_synced() end,
        needs: [@compile_step],
        fix: {:run, "mix usage_rules.sync --yes"}
      ),
      step(
        "ash_codegen",
        "touched projects' snapshots and migrations match their resources (`platform/FR-047`)",
        command: "ash.codegen --check, per project",
        scope: "ash_codegen",
        run: fn argv -> ash_codegen(argv) end,
        needs: [@compile_step],
        fix:
          {:edit,
           "the resource above, or run `mix ash.codegen <name>` with the project's domains and paths"}
      ),
      step("openspec.ash.sync", "derived spec zones match the resources",
        command: "openspec.ash.sync --check",
        run: task("openspec.ash.sync", ["--check"]),
        needs: [@compile_step],
        fix: {:run, "mix openspec.ash.sync"}
      )
    ]
  end

  defp step(name, checks, opts), do: struct!(Step, [name: name, checks: checks] ++ opts)

  defp task(name, args \\ []), do: fn argv -> Mix.Task.run(name, args ++ argv) end

  defp affected(part),
    do: fn argv -> Mix.Task.rerun("test.affected", ["--gate", "--part", part | argv]) end

  # -- fixes ----------------------------------------------------------------

  defp golden do
    case Ops.GoldenRepair.fix() |> Ops.GoldenRepair.report() do
      "" -> :ok
      report -> Mix.shell().info(String.trim_trailing(report))
    end
  end

  defp lower_hygiene do
    Ops.Gates.SourceRules.load()

    for path <-
          Ops.Gates.SourceRules.TestHygiene.lower(@root) ++
            Ops.Gates.SourceRules.PlatformMechanics.lower(@root),
        do: Mix.shell().info("lowered: #{path}")
  end

  defp write_tier_table do
    if Mix.Task.get("openspec.check"), do: Mix.Task.run("openspec.check", ["--write-tier-table"])
  end

  defp repoint do
    for %{change: change, test: test, to: to} <- Gatehouse.OpenSpec.PromotedPointers.fix(@root),
        do: Mix.shell().info("promoted: #{change} #{test} -> #{to}")

    case @root |> Gatehouse.OpenSpec.GraderRefs.fix() |> Gatehouse.OpenSpec.GraderRefs.report() do
      "" -> :ok
      report -> Mix.shell().info(String.trim_trailing(report))
    end
  end

  # -- steps that are not tasks ---------------------------------------------

  defp packages_compile_alone do
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(@root, "deps")}]

    for package <- ["axonn_engine", "axonn_platform", "axonn_model_access", "axonn_resource"] do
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

  defp package_surface do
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
  defp usage_rules_synced do
    case System.cmd("mix", ["usage_rules.sync", "--check"], cd: @root, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {output, _} ->
        Mix.raise("#{output}\nThe skills under .claude/skills/ lag their usage rules.")
    end
  end

  # In the app: from the umbrella root, `priv/gettext` resolves against the root.
  @codegen_projects [
    {"packages/axonn_platform", :axonn_platform},
    {"packages/axonn_model_access", :axonn_model_access},
    {"packages/axonn_engine", :axonn_engine},
    {"apps/axonn", :axonn}
  ]

  @doc "Each project that owns migrations, with the app whose `ash_domains` are its own."
  def codegen_projects, do: @codegen_projects

  @doc "The `mix ash.codegen` arguments that check one project's domains against its own snapshots and migrations."
  @spec codegen_args(String.t()) :: [String.t()]
  def codegen_args(dir) do
    {^dir, app} = List.keyfind(@codegen_projects, dir, 0)
    lower = for {_, other} <- @codegen_projects, other != :axonn, other != app, do: other

    domains =
      if app == :axonn,
        do: Application.get_env(:axonn, :ash_domains, []) -- Enum.flat_map(lower, &domains_of/1),
        else: domains_of(app)

    [
      "--check",
      "--domains",
      Enum.map_join(domains, ",", &inspect/1),
      "--snapshot-path",
      Path.join([@root, dir, "priv/resource_snapshots"]),
      "--migration-path",
      Path.join([@root, dir, "priv/repo/migrations"])
    ]
  end

  defp domains_of(app), do: Application.get_env(app, :ash_domains, [])

  defp ash_codegen(dirs) do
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

  defp gettext_extracted do
    case System.cmd("mix", ["gettext.extract", "--check-up-to-date"],
           cd: Path.join(@root, "apps/axonn_web"),
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        :ok

      {output, _} ->
        Mix.raise("""
        #{output}
        Fix: run `mix gettext.extract --merge` in apps/axonn_web, then translate
        the new msgids in priv/gettext/ru/LC_MESSAGES.
        """)
    end
  end

  defp shellcheck(paths) do
    case System.cmd(Path.join(@root, "ops/scripts/shellcheck.sh"), paths,
           stderr_to_stdout: true,
           cd: @root
         ) do
      {output, 0} -> Mix.shell().info(output)
      {output, _} -> Mix.raise(output)
    end
  end

  defp lock_audit(argv) do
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

  defp ansible_lint do
    case System.cmd(Path.join(@root, "ops/scripts/ansible-lint.sh"), [],
           stderr_to_stdout: true,
           cd: @root
         ) do
      {output, 0} -> Mix.shell().info(output)
      {output, _} -> Mix.raise(output)
    end
  end

  defp check(module) do
    case Gatehouse.Gates.run_check(module, @root) do
      {:ok, text} -> Mix.shell().info(text)
      {:failed, text} -> Mix.raise(text)
    end
  end

  defp package_tests(argv) do
    framework = Ops.PackageTests.packages(@root)
    dirs = if argv == [], do: framework, else: Enum.filter(argv, &(&1 in framework))

    all =
      for dir <- dirs,
          {check, finding} <- Ops.PackageTests.report(Path.join(@root, dir)),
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

  defp test_system do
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

        {out, status} =
          System.cmd("mix", ["test" | Enum.map(due, &Path.relative_to(&1, "apps/axonn"))],
            cd: app,
            env: env,
            into: "",
            stderr_to_stdout: true
          )

        File.rm_rf(tmp)

        IO.write(out)

        if status != 0, do: Mix.raise("test_system: the tests above failed")
    end
  end

  defp package_repeat(runs) do
    packages = Ops.PackageTests.packages(@root)

    changed =
      case Gatehouse.ChangedFiles.list("origin/main") do
        {:ok, paths} ->
          Enum.filter(packages, fn dir ->
            Enum.any?(paths, &String.starts_with?(&1, dir <> "/"))
          end)

        {:error, _} ->
          packages
      end

    reports =
      changed
      |> Task.async_stream(
        fn dir ->
          results =
            Ops.PackageTests.seeded_runs(Path.join(@root, dir), runs,
              side_by_side: true,
              env: [{"MIX_DEPS_PATH", Path.join(@root, "deps")}]
            )

          List.duplicate("  #{dir}: a seed ran no tests", runs - length(results)) ++
            for %{test: test, seed: seed} = report <- Ops.PackageTests.differing(results),
                do: "  #{dir}: #{test} fails with --seed #{seed}\n#{report.detail}"
        end,
        timeout: :infinity,
        max_concurrency: max(length(changed), 1)
      )
      |> Enum.flat_map(fn {:ok, lines} -> lines end)

    if reports == [],
      do: Mix.shell().info("package_repeat: #{length(changed)} changed packages steady"),
      else: Mix.raise("tests whose outcome follows the seed:\n" <> Enum.join(reports, "\n"))
  end

  defp product_tests(argv) do
    paths = argv -- ["--all"]
    whole? = paths == [] or "--all" in argv
    changed = Enum.group_by(paths, &Ops.PackageTests.owner(&1, Ops.ProductTests.apps()))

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

  # A file steady under every seed is recorded as steady under the key of its
  # closure's test-tree files, and as a pass under its full key: a lib edit reruns
  # it once in `test.affected`, a test or support edit repeats it here. Files that share the machine (machine-global,
  # `:tmp_dir`, Docker) are left to test.affected, which runs them once.
  @repeat_batch 100

  defp product_repeat(runs) do
    with {:ok, paths} <- Gatehouse.ChangedFiles.list("origin/main") do
      passes = Gatehouse.Tests.Store.default(@root)
      steady = Path.join(Path.dirname(passes), "axonn-test-steady")
      graph = Gatehouse.Tests.Affected.graph(@root, passes)

      affected = repeat_selection(paths, @root)

      selected = Gatehouse.Tests.Affected.part(graph, affected, :product)
      global = affected -- selected

      keys = %{
        pass: Gatehouse.Tests.Closure.keys_in(graph, selected),
        steady:
          Gatehouse.Tests.Closure.keys_in(graph, selected, &Gatehouse.Tests.Closure.test_tree?/1)
      }

      due = Enum.reject(selected, &Gatehouse.Tests.Store.passed?(steady, keys.steady[&1]))

      reports =
        for {app, tests} <- Enum.group_by(due, &Gatehouse.Tests.Closure.app_dir/1),
            report <- repeat_files(app, tests, runs, keys, steady, passes),
            do: report

      if reports == [],
        do:
          Mix.shell().info(
            "product_repeat: #{length(selected)} selected product tests steady, " <>
              "#{length(selected) - length(due)} already recorded, " <>
              "#{length(global)} machine-global left to test.affected"
          ),
        else:
          Mix.raise(
            "tests that fail under every seed or follow the seed, and batches no seed ran:\n" <>
              Enum.join(reports, "\n")
          )
    else
      error ->
        Mix.raise("product_repeat: no diff against origin/main: #{inspect(error)}")
    end
  end

  @fixture_tests ~r{promoted/(.*/)?support/|/contract/(support|fixtures)/}

  @doc """
  The changed `*_test.exs` files that exist under a product app's `test/`,
  but the fixtures its `test_ignore_filters` keep out of the suite.
  """
  @spec repeat_selection([String.t()], Path.t()) :: [String.t()]
  def repeat_selection(changed, root) do
    for path <- Enum.sort(Enum.uniq(changed)),
        String.ends_with?(path, "_test.exs"),
        not Regex.match?(@fixture_tests, path),
        Enum.any?(Ops.ProductTests.apps(), &String.starts_with?(path, &1 <> "/test/")),
        File.regular?(Path.join(root, path)),
        do: path
  end

  defp repeat_files(app, tests, runs, keys, steady, passes) do
    dir = Path.join(@root, app)
    files = Enum.map(tests, &Path.relative_to(&1, app))

    Mix.shell().info(
      "product_repeat: #{app}, #{length(files)} files x #{runs} seeds side by side"
    )

    batches = tests |> Enum.zip(files) |> Enum.chunk_every(repeat_batch_size())
    env = [{"AXONN_TEST_FRESH_DB", "1"} | assets_decided(app, dir, files)]
    cases = max(div(System.schedulers_online(), runs * 2), 1)

    batches
    |> Enum.with_index(1)
    |> Enum.group_by(fn {_batch, index} -> rem(index - 1, 2) end)
    |> Enum.map(fn {lane, lane_batches} ->
      Task.async(fn ->
        for {batch, index} <- lane_batches,
            report <-
              repeat_batch(app, dir, batch, "#{index}/#{length(batches)}", runs, keys,
                steady: steady,
                passes: passes,
                env: env,
                max_cases: cases,
                first_partition: lane * runs + 1
              ),
            do: report
      end)
    end)
    |> Task.await_many(:infinity)
    |> Enum.concat()
  end

  defp repeat_batch_size do
    case Integer.parse(System.get_env("AXONN_REPEAT_BATCH", "")) do
      {size, ""} when size > 0 -> size
      _ -> @repeat_batch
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

  defp repeat_batch(app, dir, batch, label, runs, keys, opts) do
    files = Enum.map(batch, &elem(&1, 1))
    steady = opts[:steady]
    passes = opts[:passes]

    results =
      Ops.PackageTests.seeded_runs(dir, runs,
        files: files,
        side_by_side: true,
        env: opts[:env],
        max_cases: opts[:max_cases],
        first_partition: opts[:first_partition],
        progress: &Mix.shell().info("product_repeat: #{app} batch #{label} " <> &1)
      )

    failed =
      for {_seed, failures} <- results, %{file: file} <- failures, into: MapSet.new(), do: file

    if length(results) == runs do
      for {test, file} <- batch, file not in failed do
        Gatehouse.Tests.Store.record(steady, keys.steady[test])
        Gatehouse.Tests.Store.record(passes, keys.pass[test])
      end
    end

    unstarted =
      if length(results) < runs,
        do: ["  #{app} batch #{label}: #{runs - length(results)} of #{runs} seeds ran no tests"],
        else: []

    always =
      for {seed, failures} <- Enum.take(results, 1),
          %{test: test} <- failures,
          Enum.all?(results, fn {_seed, other} -> Enum.any?(other, &(&1.test == test)) end),
          do: "  #{app}: #{test} fails under every seed, --seed #{seed} among them"

    %{seeded: seeded, load: load} =
      Ops.PackageTests.settle(dir, results, env: [{"AXONN_TEST_FRESH_DB", "1"}])

    for entry <- load, do: Mix.shell().info(Ops.PackageTests.load_line(entry))

    reports =
      unstarted ++
        always ++
        for %{test: test, seed: seed} = differing <- seeded,
            do: "  #{app}: #{test} fails with --seed #{seed}#{starved(differing[:pool])}"

    if reports != [] do
      Mix.shell().info(
        "product_repeat: #{app} batch #{label} ran, from #{app}:\n  " <> Enum.join(files, "\n  ")
      )
    end

    reports
  end

  defp starved(nil), do: ""
  defp starved(pool), do: " (#{pool})"

  defp where(dir, %{file: nil}), do: dir
  defp where(dir, %{file: file, line: nil}), do: "#{dir}/#{file}"
  defp where(dir, %{file: file, line: line}), do: "#{dir}/#{file}:#{line}"

  defp source_rules do
    Ops.Gates.SourceRules.main([])
  end

  defp quarantine do
    {failing, reported} = Gatehouse.Tests.Quarantine.main(@root)

    for line <- reported, do: Mix.shell().info([:yellow, "  reported:" <> line])

    case failing do
      [] -> Mix.shell().info("quarantine: clean")
      findings -> Mix.raise("quarantine report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp gate_answers(argv), do: Mix.Task.rerun("axonn.engine.gate_answers", argv)

  defp test_put_env(argv) do
    case Ops.TestPutEnv.main(argv) do
      [] -> Mix.shell().info("test_put_env: clean")
      findings -> Mix.raise("test put_env report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp journey_acts(argv) do
    case Ops.JourneyActs.main(argv) do
      [] -> Mix.shell().info("journey_acts: clean")
      findings -> Mix.raise("journey acts report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp canvas_editor_tests do
    package = Path.join(@root, "packages/canvas-editor")
    tests = Path.wildcard(Path.join(package, "test/*.test.js"))

    case System.cmd("node", ["--test" | tests], cd: package, stderr_to_stdout: true) do
      {_output, 0} -> Mix.shell().info("canvas_editor: #{length(tests)} test files green")
      {output, _status} -> Mix.raise("canvas_editor: node --test failed\n" <> output)
    end
  end
end
