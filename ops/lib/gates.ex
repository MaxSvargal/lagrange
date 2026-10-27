defmodule Ops.Gates do
  @moduledoc """
  Axonn's gate lists for `Gatehouse.Gates`: the steps of `precommit`,
  `prepush` and `openspec.check` as data, and the fixes `mix fix` runs
  (`verification/FR-044`, `FR-045`, `FR-046`).
  """

  @behaviour Gatehouse.Gate

  alias Gatehouse.Step
  alias Ops.Gates.Runs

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
    Runs.repoint()
    Runs.lower_hygiene()
    Runs.write_tier_table()
    if "--golden" in argv, do: Runs.golden()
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
            run: &Runs.lock_audit/1,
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
              run: fn _argv -> Runs.test_system() end,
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
              run: fn _argv -> Runs.package_repeat(3) end,
              after: suites,
              fix: repeat_fix
            ),
            step(
              "product_repeat",
              "the product test files this push changed give the same outcome under 3 seeds (`testing/FR-015`)",
              run: fn _argv -> Runs.product_repeat(3) end,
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
        run: fn _argv -> Runs.packages_compile_alone() end,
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
          "apps/axonn_web/assets/canvas-editor/**"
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
      step("app_release", "the committed platform release matches its packages",
        command: "axonn.app_release --check",
        paths: [
          "packages/{lagrange_app,lagrange_gen,lagrange_test_kit,gatehouse}/**",
          "apps/axonn/priv/app_release/**",
          "apps/axonn/lib/axonn/design/backend/app_release.ex"
        ],
        run: task("axonn.app_release", ["--check"]),
        needs: [@compile_step],
        fix: {:run, "cd apps/axonn && mix axonn.app_release"}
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
          "packages/lagrange_gen/priv/base/**",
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
        run: fn _argv -> Runs.gettext_extracted() end,
        needs: [@compile_step],
        fix: {:run, "cd apps/axonn_web && MIX_ENV=dev mix gettext.extract --merge"}
      ),
      step("canvas_editor", "the editor engine's own node tests",
        command: "node --test",
        paths: ["apps/axonn_web/assets/canvas-editor/**"],
        run: fn _argv -> Runs.canvas_editor_tests() end,
        after: [],
        fix: {:edit, "the failing test above, under apps/axonn_web/assets/canvas-editor/"}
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
          "ops/lib/gates/product_rules/**",
          "ops/seams.exs",
          "ops/test/**",
          "ops/lib/domain_graph.ex",
          "**/*.sh"
        ],
        run: fn _argv -> Runs.source_rules() end,
        guards: :security,
        needs: [@compile_step],
        fix: {:edit, "each file:line above, or permit it in its rule"}
      ),
      step("shellcheck", "shell scripts pass shellcheck at warning severity",
        command: "ops/scripts/shellcheck.sh",
        scope: "shellcheck",
        run: fn argv -> Runs.shellcheck(argv) end,
        after: [],
        fix: {:edit, "each file:line shellcheck printed above"}
      ),
      step("ansible_lint", "the Ansible tree passes ansible-lint, production profile",
        command: "ops/scripts/ansible-lint.sh",
        paths: [
          "ops/ansible/**",
          "packages/lagrange_host/priv/ansible/**",
          "ops/scripts/ansible-lint.sh"
        ],
        run: fn _argv -> Runs.ansible_lint() end,
        after: [],
        fix: {:edit, "each file:line above"}
      ),
      step(
        "prewarm_lock",
        "the prebuilt dependency lock is the one the host's build leaves unchanged (`design/FR-179`)",
        command: "lagrange_gen.prewarm.lock",
        paths: [
          "docker/sandbox-prewarm/**",
          "mise.toml",
          "ops/ansible/roles/runtime/files/prewarm-build.sh",
          "apps/axonn/lib/axonn/design/materializer/scaffold.ex"
        ],
        run: fn _argv -> Runs.prewarm_lock() end,
        fix: {:run, "mix lagrange_gen.prewarm.lock --write"}
      ),
      step(
        "skill_budget",
        "model-invoked skill descriptions stay within #{Gatehouse.SkillBudget.ceiling(@root)} words; the router names every typed skill",
        paths: [
          ".claude/skills/**",
          ".gatehouse.exs",
          "packages/gatehouse/lib/gatehouse/skill_budget.ex"
        ],
        run: fn _argv -> Runs.check(Gatehouse.SkillBudget) end,
        fix:
          {:edit,
           "the skill above: shorten its description, set `disable-model-invocation: true`, or route it in .claude/skills/axonn/SKILL.md"}
      ),
      step(
        "package_tests",
        "a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`)",
        scope: "package_tests",
        run: fn argv -> Runs.package_tests(argv) end,
        fix: {:edit, "each file:line above; a reported ceiling overflow needs no edit"}
      ),
      step(
        "product_tests",
        "framework form, keyed, sync reason; a test.ceiling overflow is reported (`testing/FR-011`..`FR-015`)",
        scope: "product_tests",
        run: fn argv -> Runs.product_tests(argv) end,
        fix: {:edit, "each file:line above; a reported ceiling overflow needs no edit"}
      ),
      step(
        "quarantine",
        "quarantine tags are owned and dated; the cap is reported (`testing/FR-050`)",
        run: fn _argv -> Runs.quarantine() end,
        fix: {:edit, "fix the test above, drop its tag"}
      ),
      step(
        "flow_steps",
        "every step name a flow held still resolves (`agents/FR-544`)",
        run: fn argv -> Mix.Task.rerun("lagrange.engine.flow_steps", argv) end,
        fix: {:edit, "add the `was:` or `retire` the report names"}
      ),
      step(
        "gate_answers",
        "test gate answers are declared, via the kit (`testing/FR-034`)",
        scope: "gate_answers",
        run: fn argv -> Runs.gate_answers(argv) end,
        fix: {:edit, "each file:line above: a declared action, `refuses: true` or answer/3"}
      ),
      step(
        "test_put_env",
        "a test declares its config and OS env, never `put_env` (`testing/FR-039`, `FR-049`)",
        scope: "test_put_env",
        run: fn argv -> Runs.test_put_env(argv) end,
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
          "packages/lagrange_test_kit_web/lib/**/*.ex",
          "ops/lib/journey_acts.ex"
        ],
        run: fn argv -> Runs.journey_acts(argv) end,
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
          Mix.Task.rerun("gatehouse.compile_connected", [])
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
        "boundary.packages",
        "each package compiles with warnings as errors, and every project runs the boundary compiler (`verification/FR-089`, `FR-090`)",
        scope: "boundary.packages",
        run: &Runs.boundary_packages/1,
        needs: [@compile_step],
        after: [],
        fix:
          {:edit, "the module above: put it in a boundary, or give the project an exemption row"}
      ),
      step(
        "package_surface",
        "stale API/DSL docs fail; unused exports/options, data logic, env reads, kit calls reported (`platform/FR-040`..`FR-042`, `FR-061`, `FR-063`, `testing/FR-055`)",
        command: "package_surface",
        paths: ["packages/**", "apps/*/{lib,test,dev}/**/*.{ex,exs}", "ops/lib/kit_surface.ex"],
        run: fn _argv -> Runs.package_surface() end,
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
        run: fn _argv -> Runs.check(Gatehouse.Tests.RuleTests) end,
        fix:
          {:edit,
           "the rule above: move it into its DSL's verifier, or its row in ops/baselines/rule_tests.tsv"}
      ),
      step(
        "effects.check",
        "external calls and after-commit enqueues from a resource change past the allowance (`platform/FR-023`)",
        run: task("effects.check", ["apps/*/lib"]),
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
        run: fn _argv -> Runs.usage_rules_synced() end,
        needs: [@compile_step],
        fix: {:run, "mix usage_rules.sync --yes"}
      ),
      step(
        "ash_codegen",
        "touched projects' snapshots and migrations match their resources (`platform/FR-047`)",
        command: "ash.codegen --check, per project",
        scope: "ash_codegen",
        run: fn argv -> Runs.ash_codegen(argv) end,
        needs: [@compile_step],
        fix:
          {:edit,
           "the resource above, or run `mix ash.codegen <name>` with the project's domains and paths"}
      ),
      step(
        "migrations.check",
        "an added platform migration leaves the schema usable by the serving release (`deployment/FR-072`)",
        paths: [
          "apps/*/priv/repo/migrations/**",
          "packages/*/priv/repo/migrations/**",
          "apps/axonn/dev/mix_tasks/migrations.check.ex"
        ],
        run: task("migrations.check"),
        needs: [@compile_step],
        fix:
          {:edit,
           "the migration above: expand now and contract in a later deploy, or mark the contracting migration `@contraction true`"}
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
end
