defmodule Ops.Gates do
  @moduledoc """
  Lagrange's gate lists for `Gatehouse.Gates`: the steps of `precommit`,
  `prepush` and `openspec.check` as data, and the fixes `mix fix` runs
  (`verification/FR-044`, `FR-045`, `FR-046`).
  """

  @behaviour Gatehouse.Gate

  import Gatehouse.Steps, only: [task: 1, task: 2]

  alias Gatehouse.Step
  alias Ops.Gates.Runs

  @root Path.expand("../..", __DIR__)
  # The package code a check that reads sources opens (`gates/FR-031`).
  @package_code ["packages/*/{lib,test_kit,dev,test}/**"]
  @compile_step "compile"
  @git_pins "ops/baselines/git_pins.tsv"
  # Reads the tree and waits for nothing: the prepush's first step, which `compile` waits for (`gates/FR-026`).
  @first_step "worktree_check"
  # They read the diff's text, so one run alone by name compiles nothing (`deployment/FR-9364`).
  @diff_guards ["readonly", "task_ledger"]
  @build_writers ["boundary.packages", "gettext", "ash_codegen"]
  # The writers that report each package to `Gatehouse.Tests.BuildRegistry`,
  # the keys of `Runs.build_writers/1`, so the suites step does not wait for
  # their whole step (`testing/FR-1124`).
  @per_package_writers ["boundary.packages", "gettext"]
  @off_the_chain ["gettext", "ash_codegen"]
  # The class of every static step (`testing/FR-1116`): `:alone` runs right
  # after `compile`, before any other static step; `:reads` then runs beside
  # every other step; `:writes` keeps its place in the chain.
  @classes %{
    "compile" => :writes,
    "boundary.packages" => :writes,
    "gettext" => :writes,
    "ash_codegen" => :writes,
    "package_surface" => :writes,
    "complexity" => :writes,
    "layers" => :alone,
    "format" => :alone,
    "worktree_check" => :reads,
    "deps_own" => :alone,
    "deps.unlock" => :reads,
    "source_rules" => :reads,
    "text" => :reads,
    "proposal_checks" => :reads,
    "proposed_contract" => :reads,
    "readonly" => :reads,
    "shebang_mode" => :reads,
    "prompt_names" => :reads,
    "rule_checks" => :reads,
    "doctests" => :reads,
    "dsl_examples" => :reads,
    "dsl_rules" => :reads,
    "doc_links" => :reads,
    "task_ledger" => :reads,
    "mechanism_freeze" => :reads,
    "replay_keys" => :reads,
    "shellcheck" => :reads,
    "alias_check" => :reads,
    "ceilings" => :reads,
    "time_budget" => :reads,
    "ansible_lint" => :reads,
    "role_render" => :reads,
    "package_tests" => :reads,
    "tree_guards" => :writes,
    "platform_inventory" => :reads,
    "quarantine" => :reads,
    "gate_answers" => :reads,
    "test_put_env" => :reads,
    "deprecations" => :reads,
    "starter" => :reads,
    "registries" => :reads,
    "rule_tests" => :reads,
    "signal_listeners" => :reads,
    "pubsub_check" => :reads,
    "described_actions" => :reads,
    "migrations.check" => :reads,
    "check_comments" => :reads,
    "image_packages" => :reads,
    "dead_paths" => :reads,
    "openspec.check" => :reads,
    "sobelow" => :reads,
    "deps.audit" => :reads,
    "git_pins" => :reads
  }
  # The cheap tier (`testing/FR-1292`, design D2 of
  # `run-a-gates-cheap-tier-first`): the steps defined here whose median over
  # three idle `--all` runs was at most 15 s (MEASURED 2026-11-19); the
  # built-ins of `Gatehouse.Steps` carry their own tier.
  @cheap [
    "compile",
    "format",
    "replay_keys",
    "tree_guards",
    "signal_listeners",
    "migrations.check",
    "check_comments",
    "image_packages",
    "ash_codegen"
  ]
  @slotted [
    "starter",
    "source_rules",
    "openspec.check",
    "shellcheck",
    "ansible_lint",
    "role_render",
    "gettext",
    "ash_codegen",
    "deps.audit"
  ]

  @doc "The repository root."
  def root, do: @root

  @doc "The class of each static step: `:reads`, `:writes` or `:alone`."
  @spec classes() :: %{String.t() => :reads | :writes | :alone}
  def classes, do: @classes

  @preset_skips %{
    "graph" => "Lagrange is the framework: gatehouse.api checks every package's api.snapshot",
    "tier" => "Lagrange is the framework: no internal framework module is foreign to it",
    "connection" => "Lagrange is the framework: it sets no product config",
    "settings" =>
      "every gate run reads .gatehouse.exs through Gatehouse.Config.read/0 before its first step and stops on a setting it refuses",
    "template_lock" => "Lagrange is the framework: its test template builds against its own lock",
    "domain_boundaries" =>
      "Lagrange is the framework: boundary.packages compiles every package's boundaries",
    "upstream_pins" =>
      "Lagrange is the framework: it is the upstream and overrides no upstream pin",
    "retired_helpers" =>
      "Lagrange retires no product's test helpers; SuiteChecks.report/2 runs the :retired check over each package",
    "test_integrity" => "runs as Gatehouse.SourceRules.TestIntegrity under source_rules",
    "test.affected" => "runs as the `affected` step beside the package suites",
    "Gatehouse.OpenSpec.Effect" =>
      "the step freeze of end-every-gate-warning (verification/FR-1175) holds new steps; Lagrange.Loop.EffectCheck reads each landed effect at its due time",
    "Gatehouse.OpenSpec.ApprovedEdits" =>
      "the step freeze of end-every-gate-warning (verification/FR-1175) holds new steps; the draft-branch guard of verification/FR-1429 joins openspec.check when the freeze ends"
  }

  # verification/FR-1176: the owner and end of each warning, by the verdicts
  # of end-every-gate-warning (design D3); `:report` for the warn class of
  # the refusal register (verification/FR-9192).
  @warns %{
    "bookkeeping.debt" => :report,
    "source_rules" => [change: "end-every-gate-warning", until: ~D[2026-12-07]],
    "prompt_names" => :report,
    "complexity" => :report,
    "layers" => :report,
    "package_surface" => :report,
    "deprecations" => :report,
    "registries" => [change: "end-every-gate-warning", until: ~D[2026-12-07]],
    "rule_tests" => :report,
    "spec bytes" => :report,
    "person files" => :report,
    "scr status" => :report,
    "change folder" => :report,
    "docs.rules" => :report,
    "consumers" => :report,
    "time_budget" => :report,
    "package_tests" => [change: "give-every-ratchet-an-owner-and-an-end", until: ~D[2026-12-31]]
  }

  @impl true
  def steps(gate),
    do: gate |> list() |> Enum.map(&%{&1 | warns: Map.get(@warns, &1.name, &1.warns)})

  @doc "The seconds a whole run of `gate` may take before it prints a `budget:` line (`gates/FR-027`)."
  def run_budget_s(:openspec_check), do: 30
  def run_budget_s(_gate), do: nil

  @doc """
  The product preset's steps (`Gatehouse.Preset.steps/2`) Lagrange's gates
  run under another name or leave out, each with why (`testing/FR-1132`).
  """
  def preset_skips, do: @preset_skips

  @impl true
  def tables do
    [
      {:precommit, :steps, "`mix precommit`"},
      {:prepush, :steps, "`mix check`"},
      {:openspec_check, :checks, "`mix openspec.check`"},
      {:live, :steps, "`mix gatehouse.run live`"}
    ]
  end

  @impl true
  def wrap(:prepush, run) do
    System.put_env("LAGRANGE_PREPUSH", "1")

    # testing/FR-1124: open before any writer or the suites step starts.
    Gatehouse.Tests.BuildRegistry.with_open(@root, Runs.build_writers(@root), fn ->
      guarded(run)
    end)
  end

  def wrap(_gate, run), do: guarded(run)

  defp guarded(run) do
    guard = Ops.Gates.Guard.start()

    try do
      run.()
    else
      result ->
        case Ops.Gates.Guard.stop(guard) do
          [] ->
            result

          moved ->
            Mix.raise(
              "the Mix project or working directory changed while a step ran beside others: " <>
                inspect(moved)
            )
        end
    after
      Ops.Gates.Guard.stop(guard)
    end
  end

  @impl true
  def fixes(_argv) do
    Runs.repoint()
    Runs.lower_hygiene()
    Mix.Task.rerun("gatehouse.openspec.citations", ["--remap", "--write"])
  end

  @doc "The steps of a gate list, in run order."
  @spec list(:precommit | :prepush | :openspec_check | :live) :: [Step.t()]
  def list(:precommit) do
    deps_own = Gatehouse.Steps.step(:deps_own)

    rest =
      (Enum.reject(checks(), &(&1.name in ["starter", "layers"])) ++
         [proposal_checks() | Gatehouse.OpenSpec.steps(:precommit, @root)])
      |> fan_out()
      |> Enum.map(&%{&1 | needs: Enum.uniq([deps_own.name | &1.needs])})

    [deps_own | rest]
  end

  def list(:prepush) do
    [compile | rest] = checks()
    compile = %{compile | needs: [@first_step]}
    rest = Enum.map(rest, &flake_gate(&1, "prepush"))

    static =
      ([
         worktree_check(),
         compile | Enum.map(rest, &fail_late_deprecations/1)
       ] ++
         [
           step("openspec.check", "every OpenSpec and docs process check",
             # testing/FR-1290, testing/FR-1172: `mix prepush --all` reaches
             # the task through `GATEHOUSE_ALL`.
             command: "openspec.check",
             run: task("openspec.check"),
             # testing/FR-1106: a PATH without the OpenSpec CLI ends the gate before its first step.
             tools: ["openspec"],
             actor: true,
             needs: [@compile_step],
             load: :steady,
             fix: {:edit, "what the Fix: line under each failing check above names"}
           ),
           Gatehouse.Steps.step(:"deps.audit"),
           git_pins()
         ])
      |> Enum.map(&beside_suites/1)
      |> fan_out()

    checked = Enum.map(static, & &1.name)

    lane_fix = {:edit, "the failing test in the lane log above"}

    tests =
      for step <- [
            step(
              "affected",
              "unpassed tests, graders and due tiers (`testing/FR-003`); waits only for the steps that write the builds it reads (`testing/FR-1115`)",
              command: "test.affected",
              # testing/FR-1291: the lanes print their totals and ten serial rows.
              run: fn argv ->
                Mix.Task.rerun("test.affected", ["--gate", "--gate-name", "prepush" | argv])
              end,
              guards: :isolation,
              suites: true,
              fix: lane_fix
            )
          ],
          do: %{step | needs: stage_needs(step, checked), after: step.after || []}

    static ++
      tests ++
      [
        step("test.quarantine", "the quarantined tests (report)",
          run: fn _argv -> Mix.Task.rerun("gatehouse.quarantine", []) end,
          needs: checked,
          after: Enum.map(tests, & &1.name),
          fix: lane_fix
        ),
        step(
          "canary",
          "the blocking products build at this Lagrange commit, the rest on a host after the push lands (`LAGRANGE_CANARY=0` skips) (`testing/FR-295`); a removed package a product names refuses (`testing/FR-1043`)",
          command: "lagrange.canary",
          run: fn _argv -> Ops.Canary.report(@root) end,
          inputs: fn -> Ops.Canary.stamp(@root) end,
          needs: [@compile_step],
          after: ["package_surface"],
          slot: "step",
          fix:
            {:edit,
             "the product printed above: file its fix with the Lagrange commit it names; on a refusal, drop the removed package from the product first"}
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

  # gates/FR-028: every step within 5 s; the checks start at once, side by side.
  def list(:openspec_check) do
    Enum.map(openspec_checks(), &%{&1 | budget_s: 5})
  end

  # gates/FR-085: what `Gatehouse.OpenSpec.Tree.load/2` and
  # `Gatehouse.OpenSpec.settings/1` read.
  @spec_changes [".gatehouse.exs", "openspec/changes/**"]
  @spec_all [".gatehouse.exs", "openspec/**"]

  defp openspec_checks do
    [
      spec_check("change shape", Gatehouse.OpenSpec.ChangeShape,
        paths: @spec_changes,
        fix:
          {:edit,
           "each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/; each task printed above: name a tier `openspec: [tiers:]` lists"}
      ),
      spec_check("change files", Gatehouse.OpenSpec.ChangeFiles,
        paths: @spec_changes,
        fix:
          {:edit,
           "each file printed above: move a one-off script to the scratchpad, a grader under contract/, an output under evidence/"}
      ),
      spec_check("change folder", Gatehouse.OpenSpec.ChangeFolder,
        paths: @spec_changes,
        fix: {:edit, "each entry printed above: move it under the change's evidence/"}
      ),
      spec_check("journals", Gatehouse.Store.Journals,
        whole: "reads each file a journal row of the store names",
        fix:
          {:edit,
           "each journal printed above: give it a `# schema:` first line and list it under `append_only:` and `readonly:`"}
      ),
      spec_check("consumers", Gatehouse.OpenSpec.Consumers,
        whole: "reads the paths a proposal names in this repository and in sibling checkouts",
        paths: nil,
        fix:
          {:edit,
           "each draft printed above: declare its level:, and give a platform draft a ## Consumers section with two consumers, the first naming a path, and Cost: and Escape hatch: lines"}
      ),
      spec_check("metric line", Gatehouse.OpenSpec.MetricLine,
        paths: [".gatehouse.exs", "openspec/changes/*/.openspec.yaml"],
        fix:
          {:edit,
           "each draft printed above: add `metric: NAME lower|higher` to its .openspec.yaml, NAME matching [a-z][a-z0-9_]*"}
      ),
      spec_check("openspec validate", Gatehouse.OpenSpec.Validity,
        paths: [".gatehouse.exs", "openspec/**", "packages/gatehouse_openspec/priv/openspec/**"],
        fix: {:edit, "the change file and line `openspec validate --all` printed above"}
      ),
      spec_check("openspec.ids.check", Gatehouse.OpenSpec.Ids,
        paths: @spec_all,
        fix:
          {:edit,
           "the colliding id printed above in the open change; `mix openspec.id.next` gives a free one"}
      ),
      spec_check("unreserved ids", Gatehouse.OpenSpec.UnreservedIds,
        whole: "reads the id reservations held by git refs and the specs of every branch",
        paths: nil,
        actor: true,
        fix:
          {:edit,
           "each id printed above: run the `mix gatehouse.openspec.id_next --claim ID` it names, or renumber to the free id it names"}
      ),
      spec_check("freeze", Gatehouse.OpenSpec.Freeze,
        paths: @spec_all,
        fix:
          {:edit,
           "each requirement printed above: drop it, remove one as large, or state `Freeze reason: <text>` in the delta"}
      ),
      spec_check("openspec.status.check", Gatehouse.OpenSpec.Status,
        paths: @spec_all ++ ["ops/baselines/*.ceiling"],
        actor: true,
        fix:
          {:edit, "each change printed above: its status in tasks.md must match its ticked tasks"}
      ),
      spec_check("inferred dependencies", Gatehouse.OpenSpec.InferredDependencies,
        paths: @spec_all,
        actor: true,
        fix: {:run, "mix gatehouse.openspec.status --fix"}
      ),
      spec_check("proposed contract", Gatehouse.OpenSpec.ProposedContract,
        paths: @spec_all ++ ["mix.exs", "packages/*/mix.exs", "ops/mix.exs"],
        fix:
          {:edit,
           "each draft printed above: list in proposed/contract.yaml every scenario its tasks name, and only its own spec's scenarios"}
      ),
      spec_check("ticked without a contract", Gatehouse.OpenSpec.TickedWithoutContract,
        paths: @spec_changes,
        fix: {:edit, "each change printed above: approve its proposed contract"}
      ),
      spec_check("contract test location", Gatehouse.OpenSpec.ContractTestLocation,
        whole: "reads the files the misfiled_contracts: globs of the settings name",
        fix: {:edit, "each contract test printed above: move it to the path it names"}
      ),
      spec_check("change path ref", Gatehouse.OpenSpec.ChangePathRefs,
        whole: "reads every test file of every package",
        fix: {:edit, "each file printed above: move the file it loads into test/support"}
      ),
      spec_check("pending graders", Gatehouse.OpenSpec.PendingGraders,
        paths: @spec_changes,
        fix:
          {:edit,
           "each grader printed above: name an unticked task of its change in `pending:`, or drop the tag"}
      ),
      spec_check("scenario links", Gatehouse.OpenSpec.ScenarioLinks,
        whole: "reads the tests of every package and the baseline of the settings",
        fix:
          {:edit,
           "each finding printed above: key a test by the scenario id, or fix the key's module or function; an unlinked scenario may take a baseline row"}
      ),
      spec_check("spec bytes", Gatehouse.OpenSpec.SpecBytes,
        paths: @spec_all,
        fix:
          {:edit,
           "each spec printed above only if you want it shorter; a row file named no longer read: delete it"}
      ),
      spec_check("design bytes", Gatehouse.OpenSpec.DesignBytes,
        paths: @spec_all,
        fix: {:edit, "each design.md printed above only if you want it shorter"}
      ),
      spec_check("archive index", Gatehouse.OpenSpec.ArchiveIndex,
        paths: @spec_all,
        fix: {:run, "mix gatehouse.openspec.archive_index --write"}
      ),
      spec_check("archive binaries", Gatehouse.OpenSpec.ArchiveBinaries,
        paths: [".gatehouse.exs", "openspec/changes/archive/**"],
        fix:
          {:edit,
           "each file printed above: record it in its change's evidence/README.md with the revision that holds it, then delete it"}
      ),
      spec_check("host addresses", Gatehouse.OpenSpec.HostAddresses,
        paths: [".gatehouse.exs"],
        fix:
          {:edit,
           "each line printed above: record the address with the `hosts add` command it names and write the host's name"}
      ),
      spec_check("obligation lock", Gatehouse.OpenSpec.ObligationLock,
        paths: @spec_all,
        fix:
          {:edit,
           "each requirement printed above: restore its obligation, or run `mix gatehouse.openspec.lock --write` in the same commit when the change means it"}
      ),
      spec_check("spec refs", Gatehouse.OpenSpec.SpecRefs,
        whole: "resolves each ref against `git ls-files` of the whole tree",
        fix:
          {:edit,
           "each ref printed above: point it at the module or file that exists now, or drop it; an intended absence takes a baseline row"}
      ),
      spec_check("cited ids", Gatehouse.OpenSpec.CitedIds,
        whole: "reads every file the git diff and `git ls-files` name",
        fix:
          {:edit,
           "each citation above: cite an id a spec holds, or bring the requirement into a spec; `mix gatehouse.openspec.cited --write` rewrites the rows"}
      ),
      spec_check("cited ids lowered", Gatehouse.OpenSpec.CitedIds.Lowered,
        whole: "reads every file the git diff and `git ls-files` name",
        fix: {:run, "mix gatehouse.openspec.cited --write"}
      ),
      spec_check("archived scenarios promoted", Gatehouse.OpenSpec.ArchivedScenarios,
        whole: "reads the test files the archived rows name",
        fix: {:edit, "each finding above: `mix fix` for a rename, else restore the scenario"}
      ),
      spec_check("grader refs", Gatehouse.OpenSpec.GraderRefs,
        whole:
          "reads every `.ex` and `.exs` file `git ls-files` names and the history of renames",
        fix: {:run, "mix fix"}
      ),
      spec_check("lessons", Gatehouse.OpenSpec.Lessons,
        paths:
          @spec_all ++
            [
              "ops/lib/gates**",
              "packages/gatehouse/lib/**",
              "packages/gatehouse_openspec/lib/**",
              "**/lib/mix/tasks/*.ex"
            ],
        fix:
          {:edit,
           "each lessons: entry printed above: name a signature the ledger holds, a requirement its spec holds, and a gate step, contract test or mix task as the check"}
      ),
      spec_check("citations", Gatehouse.OpenSpec.Citations,
        whole: "reads each file and line a citation names",
        fix:
          {:edit,
           "each citation printed above: point it at a path and line that exist, or cite the design's ## Evidence"}
      ),
      spec_check("forward review", Gatehouse.OpenSpec.ForwardReview,
        paths: @spec_changes ++ ["openspec/schemas/**"],
        fix:
          {:edit,
           "each heading printed above: answer it under ## Forward review of design.md, or write `n/a: <reason>`; `Options` opens with `One-way door:` or `Two-way door:`"}
      ),
      ash_sync(),
      %Step{
        name: "evidence",
        whole: "reads each file an `Evidence:` link of a spec resolves to",
        paths: ["**"],
        checks:
          "no dated paragraph waits to move into its archived delta, and each `Evidence:` line links one that resolves (`verification/FR-1071`)",
        run: task("gatehouse.openspec.evidence", ["--check"]),
        fix:
          {:edit,
           "each spec line printed above: point the `Evidence:` line at the archived delta that holds it, or delete it; `mix gatehouse.openspec.evidence` moves a dated paragraph"}
      },
      spec_check("person files", Gatehouse.OpenSpec.PersonFiles,
        whole: "reads each file of the changes and the person files of the settings",
        fix: {:run, "mix gatehouse.needs_person --migrate --write"}
      ),
      spec_check("scr status", Gatehouse.OpenSpec.ScrStatus,
        whole: "reads each SCR file the changes hold",
        fix:
          {:edit,
           "each SCR printed above: `mix gatehouse.needs_person --migrate --write` for an old status, else fill its `## Decision` lines"}
      ),
      %Step{
        name: "gates.check",
        whole: "reads the gate lists, which every package and the settings feed",
        paths: ["**"],
        run: task("gates.check"),
        fix: {:edit, "the step printed above: give it a `fix:` in `ops/lib/gates.ex`"}
      },
      %Step{
        name: "tier table",
        whole: "reads the tier tags of the tests of every package",
        paths: ["**"],
        run: task("lagrange_test_kit.tier_table"),
        fix: {:run, "mix lagrange_test_kit.tier_table --write"}
      },
      %Step{
        name: "docs.rules",
        whole: "reads every doc and the gate steps the rules name",
        paths: ["**"],
        run: task("docs.rules"),
        fix:
          {:edit,
           "each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)`"}
      },
      spec_check("bookkeeping.attributes", Gatehouse.Bookkeeping.Attributes,
        whole: "reads `git ls-files` of the bookkeeping globs and their attributes",
        fix:
          {:edit,
           "`.gitattributes`: give each file printed above the `merge=bookkeeping` attribute"}
      ),
      spec_check("bookkeeping.debt", Gatehouse.Bookkeeping.Debt,
        whole: "reads the ratchet and baseline files the settings name and today's date",
        paths: nil,
        fix:
          {:edit,
           "each row printed above: pay it, or give it `# owner: <handle> until: <date>`; each file: an entry in `bookkeeping: [ratchets:]`"}
      ),
      spec_check("bookkeeping.raises", Gatehouse.Bookkeeping.Raises,
        whole: "reads the ratchet files the settings name, here and on the base",
        paths: nil,
        fix:
          {:edit,
           "each row printed above: end it with `# change: <id>` naming the change whose design decided it, or keep its base value"}
      ),
      spec_check("raise decided", Gatehouse.OpenSpec.RaiseDecided,
        whole: "reads the design of the change each ratchet row names",
        fix:
          {:edit,
           "each row printed above: name the raised file or key in that change's design.md, or keep the row at its base value"}
      )
    ]
  end

  # Rendered, sourced and data files keep mode 100644 on purpose; every other
  # script must be 100755 (`testing/FR-1237`). Exception rule asked for in
  # openspec/changes/fail-a-gate-in-seconds-on-a-missing-input/scr/001 (SCR-001).
  @shebang_allow [
    "packages/lagrange_host/priv/ansible/roles/*/templates/*.j2",
    "packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-lib.sh",
    "packages/lagrange_host/test/fixtures/nftables/*.conf",
    "packages/lagrange_hosting/priv/ansible/roles/gateway/files/nftables.conf"
  ]

  defp shebang_mode do
    %{
      Gatehouse.Steps.step(:shebang_mode)
      | run: fn _argv -> Gatehouse.ShebangMode.run(@root, allow: @shebang_allow) end
    }
  end

  # `docs: [links:]` of `.gatehouse.exs` wins; until it is set the step reads
  # the globs of `Ops.DocLinks`.
  defp doc_links do
    %{
      Gatehouse.Steps.step(:doc_links)
      | check: Ops.DocLinks,
        run: fn argv -> Gatehouse.DocLinks.run(@root, argv, globs: Ops.DocLinks.globs()) end
    }
  end

  # Reports, not blocks, while names an open change will ship (and the
  # principles template's patch) remain: blocking waits on
  # make-the-principles-template-product-neutral task 1.2.
  defp prompt_names do
    %{
      Gatehouse.Steps.step(:prompt_names)
      | reads: [
          content: [
            ".gatehouse.exs",
            "mix.exs",
            "packages/*/mix.exs",
            "packages/*/usage-rules.md",
            "packages/*/usage-rules/**",
            "packages/*/priv/**/*.{md,yaml,yml,sh,json}",
            "packages/*/lib/**/shipped/*.md",
            "packages/*/lib/mix/tasks/**"
          ],
          paths: ["packages/**", "docs/**", "openspec/**"]
        ],
        checks:
          "every mix task and path a shipped prompt names exists (report) (`platform/FR-213`)",
        run: fn _argv ->
          case Gatehouse.Gates.run_check(Gatehouse.PromptNames, @root) do
            {:ok, ""} ->
              Mix.shell().info("prompt_names: clean")

            {_, text} ->
              Mix.shell().info([:yellow, "prompt_names: reported\n", text])
              {:warned, text}
          end
        end
    }
  end

  # The grader of `verification/FR-1069/S3`: Lagrange's own domains load
  # only in this workspace, so no package test can run the check.
  defp ash_sync do
    %Step{
      name: "ash sync",
      checks: "each Ash domain's sidecar matches its DSL (`verification/FR-1069/S3`)",
      fix: {:run, "mix gatehouse.openspec.ash_sync"},
      paths:
        @spec_all ++
          [
            "mix.exs",
            "mix.lock",
            "config/**",
            "ops/mix.exs",
            "ops/lib/**",
            "packages/*/mix.exs",
            "packages/*/config/**",
            "packages/*/lib/**"
          ],
      run: task("gatehouse.openspec.ash_sync", ["--check"])
    }
  end

  # The change-document checks at commit (`verification/FR-1305`); `openspec.check --all`
  # runs both at push.
  defp proposal_checks do
    citations = list(:openspec_check) |> Enum.find(&(&1.name == "citations"))
    review = list(:openspec_check) |> Enum.find(&(&1.name == "forward review"))

    %Step{
      name: "proposal_checks",
      checks:
        "the citations and forward review of a changed proposal or design (`verification/FR-1305`)",
      paths: ["openspec/changes/*/proposal.md", "openspec/changes/*/design.md"],
      load: :steady,
      fix: citations.fix,
      run: fn argv ->
        case {citations.run.(argv), review.run.(argv)} do
          {:ok, :ok} -> :ok
          {{:error, a}, {:error, b}} -> {:error, a <> "\n" <> b}
          {{:error, a}, _} -> {:error, a}
          {_, other} -> other
        end
      end
    }
  end

  defp spec_check(name, check, opts) do
    %Step{
      name: name,
      check: check,
      after: [],
      fix: Keyword.fetch!(opts, :fix),
      actor: Keyword.get(opts, :actor, false),
      # testing/FR-1290: a check with `paths:` passes earlier on its content key;
      # gates/FR-085: one that reads the whole tree says why in `whole:`, and
      # one that also reads refs, the date or another checkout has no key.
      paths: Keyword.get(opts, :paths, opts[:whole] && ["**"]),
      whole: opts[:whole],
      run: fn _argv ->
        case Gatehouse.Gates.run_check(check, Gatehouse.Config.root()) do
          {:ok, ""} ->
            :ok

          {:ok, text} ->
            Mix.shell().info([:yellow, "#{name}: reported\n", text])
            {:warned, text}

          {:failed, text} ->
            {:error, text}
        end
      end
    }
  end

  # Its names come from the gate lists, the rule modules and each package's Spark verifiers.
  defp rule_checks do
    %{
      Gatehouse.Steps.step(:rule_checks)
      | paths: [
          ".gatehouse.exs",
          "ops/baselines/unchecked_rules.ceiling",
          "ops/lib/gates**",
          "packages/*/usage-rules.md",
          "packages/*/usage-rules/**",
          "packages/*/priv/claude_plugin/skills/**",
          "packages/gatehouse/lib/gatehouse/**",
          "packages/*/lib/**/verifiers/**"
        ]
    }
  end

  defp doctests do
    %{
      Gatehouse.Steps.step(:doctests)
      | paths: [".gatehouse.exs", "packages/*/lib/**", "packages/*/test/**/*_test.exs"]
    }
  end

  defp worktree_check do
    step(
      @first_step,
      "the build's links resolve and its native dependencies hold their artifacts (`gates/FR-026`)",
      command: "Ops.Gates.WorktreeCheck.run/1",
      run: fn _argv -> Ops.Gates.WorktreeCheck.run(@root) end,
      tree: "checks the build's links and native artifacts, which no tracked file names",
      fix: {:command, "mix gatehouse.worktree.warm"}
    )
  end

  defp checks do
    [
      step(@compile_step, "compiles with warnings as errors",
        command: "compile --warnings-as-errors",
        run: task("compile", ["--warnings-as-errors"]),
        fix: {:edit, "the file and line the compiler above"}
      ),
      Gatehouse.Steps.step(:"deps.unlock"),
      step("format", "the formatter would change nothing",
        command: "format --check-formatted",
        scope: "format",
        run: fn argv ->
          Gatehouse.StaticCheck.parse!()
          Mix.Task.run("format", ["--check-formatted" | argv])
        end,
        load: :steady,
        fix: {:run, "mix format"}
      ),
      %{
        Gatehouse.Steps.step(:source_rules)
        | tree:
            "its rules hold checks tests once made by reading the tree, so it reads the whole tree on every gate whatever the diff (`testing/FR-1625`)"
      },
      Gatehouse.Steps.step(:text),
      Gatehouse.Steps.step(:readonly),
      shebang_mode(),
      prompt_names(),
      rule_checks(),
      doctests(),
      %{Gatehouse.Steps.step(:dsl_examples) | paths: [".gatehouse.exs", "packages/*/lib/**"]},
      %{
        Gatehouse.Steps.step(:dsl_rules)
        | paths: [".gatehouse.exs", "packages/*/lib/**", "packages/*/usage-rules.md"]
      },
      doc_links(),
      task_ledger(),
      mechanism_freeze(),
      step(
        "replay_keys",
        "a change to code a role macro injects names the replay keys it moves in the engine CHANGELOG (`engine/FR-605`)",
        command: "Ops.ReplayKeys.run/1",
        run: fn _argv -> Ops.ReplayKeys.run(@root) end,
        actor: true,
        inputs: fn -> Gatehouse.Base.inputs(@root) end,
        paths: ["packages/lagrange_engine/{lib/**,CHANGELOG.md}"],
        fix:
          {:edit,
           "packages/lagrange_engine/CHANGELOG.md: add the line the step above names, `Replay keys move for roles that use X; re-record with mix fix --golden`"}
      ),
      Gatehouse.Steps.step(:shellcheck),
      Gatehouse.Steps.step(:alias_check),
      Gatehouse.Steps.step(:ceilings),
      Gatehouse.Steps.step(:time_budget),
      step("ansible_lint", "the Ansible tree passes ansible-lint, production profile",
        command: "ops/scripts/ansible-lint.sh",
        paths: [
          "packages/*/priv/ansible/**",
          "ops/scripts/ansible-lint.sh"
        ],
        run: fn _argv -> Gatehouse.Gates.script!("ops/scripts/ansible-lint.sh", [], @root) end,
        tools: ["uvx"],
        after: [],
        fix: {:edit, "each file:line above"}
      ),
      step(
        "role_render",
        "each Molecule scenario's roles render with no undefined name, with no container (`testing/FR-1004`)",
        command: "mix host.scenarios render",
        paths: [
          "packages/*/priv/ansible/**",
          "packages/lagrange_host/priv/bin/render-roles.py",
          "packages/lagrange_host/lib/lagrange_host/molecule/render.ex",
          "packages/lagrange_host/lib/mix/tasks/host.scenarios.ex"
        ],
        run: fn _argv -> Mix.Task.rerun("host.scenarios", ["render"]) end,
        fix:
          {:edit,
           "each file:line above, or list the name under `provisioner.lagrange_render_unbound` in that scenario's molecule.yml with who sets it"}
      ),
      step(
        "package_tests",
        "a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`)",
        scope: "package_tests",
        run: fn argv -> Runs.package_tests(argv) end,
        fix: {:edit, "each file:line above; a reported ceiling overflow needs no edit"}
      ),
      step(
        "platform_inventory",
        "each platform package's domains pass `mix lagrange_test_kit.inventory` in gate mode (`testing/FR-1636`)",
        run: fn _argv -> Runs.platform_inventory() end,
        paths: ["packages/*/{lib,test_kit,config}/**", "mix.lock"],
        fix:
          {:edit,
           "the resource fact the inventory above names: cover it with a kit law or give its kit's custom reason"}
      ),
      step(
        "tree_guards",
        "the ops guards that scan every package tree pass for this tree (`testing/FR-1119`)",
        run: fn _argv -> Runs.tree_guards() end,
        load: :steady,
        paths: [
          "packages/*/{lib,test_kit,dev,test}/**",
          "ops/{lib,test}/**",
          "config/**",
          "mix.lock"
        ],
        fix: {:edit, "the guard test above: the package file it names"}
      ),
      step(
        "quarantine",
        "quarantine tags are owned and dated; the cap is reported (`testing/FR-050`)",
        run: task("gatehouse.quarantine", ["--check", "--gate", "precommit"]),
        inputs: fn -> dated_base() <> flake_ledger_stamp() end,
        reads: [
          content: [
            ".gatehouse.exs",
            "packages/*/test/**/*_test.exs",
            "packages/*/test.ceiling",
            "packages/*/test/**/*.exs"
          ],
          paths: ["openspec/changes/archive/*"]
        ],
        fix: {:edit, "fix the test above, drop its tag"}
      ),
      step(
        "gate_answers",
        "test gate answers are declared, via the kit (`testing/FR-034`)",
        scope: "gate_answers",
        reads: [content: [".gatehouse.exs"] ++ @package_code],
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
        "layers",
        "wrong-way layer refs past the ceiling fail; new compile-time edges reported (`platform/FR-025`, `FR-046`, `FR-064`)",
        command: "ops.layers check",
        run: fn _argv ->
          Mix.Task.rerun("ops.layers", ["check"])
          compile_connected()
        end,
        needs: [@compile_step],
        fix: {:edit, "the reference above: name a lower layer's public module"}
      ),
      step(
        "boundary.packages",
        "each package compiles, the kernel packages alone with warnings as errors (`engine/FR-450`, `testing/FR-1363`), and every project runs the boundary compiler (`verification/FR-089`, `FR-090`); on the diff, each changed package's test files load with warnings as errors (`verification/FR-1173`)",
        scope: "boundary.packages",
        reads: [
          content:
            [
              ".gatehouse.exs",
              "config/**",
              "mix.lock",
              "packages/*/mix.exs",
              "packages/*/config/**",
              "ops/baselines/boundary_*"
            ] ++ @package_code
        ],
        run: &Runs.boundary_packages/1,
        # testing/FR-1106: a PATH without uvx ends the gate before its first step.
        tools: ["uvx"],
        load: :steady,
        needs: [@compile_step],
        after: [],
        fix:
          {:edit,
           "the module above: fix its warning, put it in a boundary, or give the project an exemption row"}
      ),
      step(
        "starter",
        "the starter product installs, boots and runs (`platform/FR-004`, `platform/FR-065`, `platform/FR-076`)",
        run: fn _argv -> Runs.starter() end,
        load: :steady,
        after: ["boundary.packages"],
        fix: {:edit, "the package file and line the step above names"}
      ),
      step(
        "package_surface",
        "stale API/DSL docs fail; unused exports/options, data logic, env reads, kit calls reported (`platform/FR-040`..`FR-042`, `FR-061`, `FR-063`, `FR-265`, `testing/FR-055`)",
        command: "package_surface",
        paths: ["packages/**", "ops/lib/kit_surface.ex"],
        run: fn _argv -> Runs.package_surface() end,
        load: :steady,
        fix: {:edit, "the export, option or read above: use, hide or delete it"}
      ),
      %{
        Gatehouse.Steps.step(:complexity)
        | paths: ["packages/*/{lib,test}/**", "packages/*/complexity.ceiling"]
      },
      %{
        Gatehouse.Steps.step(:deprecations)
        | paths: ["packages/*/lib/**/*.ex", "packages/gatehouse/lib/gatehouse/deprecations.ex"]
      },
      %{
        Gatehouse.Steps.step(:registries)
        | paths: [
            "packages/*/{lib,test_kit,dev,test,config,priv}/**",
            "config/**",
            "ops/baselines/registries.baseline",
            ".gatehouse.exs"
          ]
      },
      step(
        "rule_tests",
        "tests enforcing a declaration rule from outside are reported (`testing/FR-085`)",
        paths: [
          "packages/*/test/**/*.exs",
          "ops/baselines/rule_tests.tsv",
          "packages/gatehouse/lib/gatehouse/tests/rule_tests.ex"
        ],
        check: Gatehouse.Tests.RuleTests,
        run: fn _argv -> Gatehouse.Gates.check!(Gatehouse.Tests.RuleTests, @root) end,
        fix:
          {:edit,
           "the rule above: move it into its DSL's verifier, or its row in ops/baselines/rule_tests.tsv"}
      ),
      step(
        "signal_listeners",
        "no inline signal listener runs in the commit of an emitter in another domain (`platform/FR-122`)",
        command: "lagrange.signals --check",
        paths: [
          "packages/*/lib/**/*.ex",
          "mix.lock",
          "ops/baselines/signal_listeners.tsv"
        ],
        needs: [@compile_step],
        run: task("lagrange.signals", ["--check"]),
        fix:
          {:edit,
           "each listener above: deliver it with AshOban.Signals, or make the operation a Reactor"}
      ),
      step(
        "pubsub_check",
        "no module outside a live view subscribes to a resource's PubSub topic (`platform/FR-120`)",
        command: "pubsub.check packages/*/lib",
        paths: [
          "packages/*/lib/**/*.ex",
          "ops/baselines/pubsub_check.tsv",
          "ops/baselines/pubsub_topics.tsv"
        ],
        needs: [@compile_step],
        run: task("pubsub.check", ["packages/*/lib"]),
        fix:
          {:edit,
           "each module above: fold the topic in a live view, or listen to a signal with AshOban.Signals"}
      ),
      step("described_actions", "every public action of a package resource has a `description`",
        paths: [
          "packages/*/lib/**/*.ex",
          "mix.lock",
          "ops/lib/described_actions.ex",
          "ops/baselines/undescribed_actions.tsv"
        ],
        needs: [@compile_step],
        check: Ops.DescribedActions,
        run: fn _argv -> Gatehouse.Gates.check!(Ops.DescribedActions, @root) end,
        fix: {:edit, "each action above: give it a `description`"}
      ),
      step(
        "gettext",
        "a package's committed gettext catalogue is what a fresh extract and merge writes",
        paths: [
          "packages/*/{lib,priv/gettext}/**",
          "packages/*/mix.exs",
          "mix.lock",
          "ops/lib/gates/runs.ex"
        ],
        run: fn _argv -> Runs.catalogues() end,
        load: :steady,
        fix:
          {:edit,
           "each package printed above: run `MIX_ENV=test mix gettext.extract --merge` in it and commit its priv/gettext"}
      ),
      step(
        "migrations.check",
        "a new package migration the serving release would not survive fails (`deployment/FR-072`, `deployment/FR-235`)",
        command: "lagrange.migrations.check --paths 'packages/*/priv/repo/migrations'",
        paths: [
          "packages/*/priv/repo/migrations/**",
          "packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex",
          "packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex"
        ],
        run: task("lagrange.migrations.check", ["--paths", "packages/*/priv/repo/migrations"]),
        fix:
          {:edit,
           "each migration above: ship it as expand then contract, or mark it `@contraction true` with its `@moves`"}
      ),
      step(
        "check_comments",
        "a comment in a base template speaks to the application's editor (`platform/FR-217`)",
        command: "lagrange_gen.check_comments",
        paths: [
          "packages/lagrange_gen/priv/base/**",
          "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.check_comments.ex"
        ],
        run: task("lagrange_gen.check_comments"),
        fix: {:edit, "each file:line above: rewrite the comment as a rule for the application"}
      ),
      step(
        "image_packages",
        "the Molecule image's packages.list is the union of the roles' package lists (`testing/FR-1090`)",
        command: "host.image_packages --check",
        paths: [
          "packages/*/priv/ansible/roles/*/defaults/main.yml",
          "packages/*/priv/ansible/roles/roles.exs",
          "packages/lagrange_host/priv/molecule/**",
          "packages/lagrange_host/lib/lagrange_host/molecule/image.ex",
          "packages/lagrange_host/lib/lagrange_host/playbook.ex",
          "packages/lagrange_host/lib/mix/tasks/host.image_packages.ex"
        ],
        needs: [@compile_step],
        run: task("host.image_packages", ["--check"]),
        fix: {:run, "mix host.image_packages"}
      ),
      Gatehouse.Steps.step(:ash_codegen),
      sobelow()
    ]
  end

  # `gates/FR-031`: the check reads each project's code outside `test/`, its
  # config and skips table; a project's findings do not depend on its tests.
  defp sobelow do
    %{
      Gatehouse.Steps.step(:sobelow)
      | reads: [
          content: [
            ".gatehouse.exs",
            "packages/*/{lib,test_kit,dev,config,priv,web}/**",
            "packages/*/{mix.exs,.sobelow-skips,.sobelow-skips.tsv,SOBELOW-SKIPS.md}"
          ]
        ]
    }
  end

  # The owner change of each gate concern (`verification/FR-1338`).
  @mechanism_owners [
    "declare-gatehouse-settings-in-one-schema",
    "rebuild-the-gates-on-one-check-kernel",
    "declare-every-rule-in-one-registry",
    "guard-an-agents-writes-from-the-readonly-setting",
    "know-who-drives-the-loop",
    "install-git-hooks-from-gatehouse-only",
    "run-every-agent-guard-from-one-hook-entry",
    "give-every-repository-one-gate-ladder-and-lane-worker",
    "run-lagrange-on-the-framework-preset",
    "admit-every-gate-run-through-one-seat",
    "record-one-verdict-per-tree",
    "declare-the-blast-radius-policy"
  ]

  defp mechanism_freeze do
    step(
      "mechanism_freeze",
      "a new step field, gate environment variable or baseline file names its owner change (`verification/FR-1338`)",
      command: "Ops.MechanismFreeze.run/2",
      run: fn _argv -> Ops.MechanismFreeze.run(@root, owners: @mechanism_owners) end,
      actor: true,
      inputs: fn -> Gatehouse.Base.inputs(@root) end,
      paths: ["packages/*/lib/**", "ops/lib/**", "ops/baselines/**"],
      fix:
        {:edit,
         "move the mechanism into its owner change, or commit it with `Change: <owner>` naming one of the owners above"}
    )
  end

  # `gates/FR-031`: the tasks.md files and SCRs under the changes, the
  # settings, and the paths a tick's evidence note names, by path alone.
  defp task_ledger do
    %{
      Gatehouse.OpenSpec.TaskLedger.step()
      | reads: [
          content: [
            ".gatehouse.exs",
            "openspec/changes/**/tasks.md",
            "openspec/changes/*/scr/*.md"
          ],
          paths: ["**"]
        ]
    }
  end

  defp git_pins do
    step(
      "git_pins",
      "each git-pinned dependency's ref sits on a branch its row in ops/baselines/git_pins.tsv names and in a release tag (`platform/FR-109`, `platform/FR-129`)",
      command: "Gatehouse.GitPins.run/2",
      run: fn _argv -> Gatehouse.GitPins.run(@root, @git_pins) end,
      inputs: fn -> dated_base() end,
      reads: [content: ["mix.lock", @git_pins]],
      fix:
        {:edit,
         "the row of ops/baselines/git_pins.tsv the step above names: the branch that holds the ref, with `# owner: <handle> until: <date>` when it is not the default branch"}
    )
  end

  defp flake_gate(%Step{name: "quarantine"} = step, gate),
    do: %{step | run: task("gatehouse.quarantine", ["--check", "--gate", gate])}

  defp flake_gate(step, _gate), do: step

  # The flake ledger's size and time, and the checkout's head and dirty files:
  # the budget reads the ledger and the push's diff (`testing/FR-916`).
  defp flake_ledger_stamp do
    ledger =
      case Gatehouse.Catches.path(@root, "flakes.tsv") &&
             File.stat(Gatehouse.Catches.path(@root, "flakes.tsv"), time: :posix) do
        {:ok, %File.Stat{size: size, mtime: mtime}} -> "#{size}:#{mtime}"
        _ -> "none"
      end

    {tree, _} =
      System.cmd("git", ["status", "--porcelain", "--untracked-files=no"],
        cd: @root,
        stderr_to_stdout: true
      )

    {head, _} = System.cmd("git", ["rev-parse", "HEAD"], cd: @root, stderr_to_stdout: true)

    " flakes " <>
      ledger <> " " <> String.trim(head) <> " " <> Integer.to_string(:erlang.phash2(tree))
  end

  # A step whose result depends on the date and the base it diffs from.
  defp dated_base, do: "#{Date.utc_today()} #{Gatehouse.Base.inputs(@root)}"

  defp fan_out(steps) do
    alone = for step <- steps, @classes[step.name] == :alone, do: step.name

    steps
    |> Enum.map(&if(&1.name in @cheap, do: %{&1 | tier: :cheap}, else: &1))
    |> Enum.map_reduce({nil, []}, fn step, {writer, alone_so_far} ->
      case @classes[step.name] do
        :alone ->
          step = %{step | run: guard_alone(step.run), after: [@compile_step | alone_so_far]}
          {step, {writer, alone_so_far ++ [step.name]}}

        :reads when step.name == @first_step ->
          {step, {writer, alone_so_far}}

        :reads when step.name in @diff_guards ->
          {%{step | after: Enum.uniq((step.after || []) ++ alone)}, {writer, alone_so_far}}

        :reads ->
          needs = Enum.uniq(step.needs ++ [@compile_step])

          {%{step | after: Enum.uniq((step.after || []) ++ alone), needs: needs},
           {writer, alone_so_far}}

        :writes when step.name == @compile_step ->
          {step, {step.name, alone_so_far}}

        :writes ->
          chained? = is_nil(step.after)
          step = %{step | after: Enum.uniq((step.after || List.wrap(writer)) ++ alone)}
          {step, {if(chained?, do: step.name, else: writer), alone_so_far}}
      end
    end)
    |> elem(0)
  end

  defp guard_alone(run) when is_function(run, 1),
    do: fn argv -> Ops.Gates.Guard.alone(fn -> run.(argv) end) end

  defp guard_alone(run), do: run

  defp beside_suites(step) do
    step =
      if step.name in @off_the_chain,
        do: %{step | after: [], needs: Enum.uniq(step.needs ++ [@compile_step])},
        else: step

    if step.name in @slotted, do: %{step | slot: "step"}, else: step
  end

  # testing/FR-1124 (design D10c): a writer that reports per package leaves
  # the suites step's needs; its lanes wait for the packages they read.
  defp stage_needs(%{suites: true}, _checked),
    do: [@compile_step | @build_writers -- @per_package_writers]

  defp stage_needs(_step, checked), do: checked

  defp fail_late_deprecations(%{name: "deprecations"} = step),
    do: %{
      step
      | checks: "deprecations more than 30 days past their removal date fail (`testing/FR-300`)",
        command: "gatehouse.deprecations --fail-after 30",
        run: task("gatehouse.deprecations", ["--fail-after", "30"])
    }

  defp fail_late_deprecations(step), do: step

  defp step(name, checks, opts), do: struct!(Step, [name: name, checks: checks] ++ opts)

  defp compile_connected do
    {_, status} =
      System.cmd("mix", ["gatehouse.compile_connected"],
        into: IO.stream(:stdio, :line),
        stderr_to_stdout: true
      )

    if status != 0, do: exit({:shutdown, status})
  end
end
