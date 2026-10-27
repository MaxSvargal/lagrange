# Gates

The steps are the aliases in `mix.exs`; this page is why they sit where they do.

## Tiers

| Tier | Runs | What |
|---|---|---|
| T0 | every iteration | `mix precommit`, `mix openspec.ash.sync --check` |
| T1 | every iteration | tests scoped to touched domains, properties at low `max_runs` |
| — | on demand | `mix mutate`, fault injection on the logic authored; never in a gate (`testing.md`) |
| T2 | per change | tenancy + policy matrices, `mix ash.codegen --check`, contract snapshots, browser journeys for the flows the change touches |
| T3 | per change | `mix openspec.ash.verify --strict`; LLM evaluator on prose residue only |
| T4 | pre-merge | trial merge with main, re-run T2 |
| — | nightly | full properties, fuzzing, chaos, soak |
| — | weekly | fault-injection audit, escape rate, judge calibration |

Compiler warnings fail. An unexpected migration is a spec
violation.

## Which gate runs what

`Ops.Gates` (`ops/lib/gates.ex`) names each step's prerequisites, scope and
fix. `mix gates.check --write` generates the table below; `mix gates.check`
fails on a difference or a step with no fix.

<!-- gates:start -->
`mix precommit`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  |  | edit the file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  |  | run `mix deps.unlock --unused`; `mix fix` runs it |
| `format` | the formatter would change nothing | diff |  |  | run `mix format`; `mix fix` runs it |
| `assets.stale` | built bundles are newer than their sources | diff | `compile` |  | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build`; `mix fix` runs it |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | diff | `compile` |  | run `cd apps/axonn && mix design.vendor_tailwind`; `mix fix` runs it |
| `app_release` | the committed platform release matches its packages | diff | `compile` |  | run `cd apps/axonn && mix axonn.app_release`; `mix fix` runs it |
| `design.lint` | design-system rules; the studio and kit ceilings are reported | diff | `compile` |  | edit each file:line above; a ceiling overflow is reported and needs no edit |
| `lint.comments` | comments state what is true now, never history | diff | `compile` |  | edit each file:line above: delete the comment or say what is true now |
| `lint.template_comments` | base-template comments speak about the application | diff | `compile` |  | edit each file:line above: rewrite as a one-line rule, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | diff | `compile` |  | run `cd apps/axonn_web && MIX_ENV=dev mix gettext.extract --merge`; `mix fix` runs it |
| `canvas_editor` | the editor engine's own node tests | diff |  |  | edit the failing test above, under apps/axonn_web/assets/canvas-editor/ |
| `source_rules` | the rules about source text (`testing/FR-026`) | diff | `compile` | security | edit each file:line above, or permit it in its rule |
| `shellcheck` | shell scripts pass shellcheck at warning severity | diff |  |  | edit each file:line shellcheck printed above |
| `ansible_lint` | the Ansible tree passes ansible-lint, production profile | diff |  |  | edit each file:line above |
| `prewarm_lock` | the prebuilt dependency lock is the one the host's build leaves unchanged (`design/FR-179`) | diff |  |  | run `mix lagrange_gen.prewarm.lock --write`; `mix fix` runs it |
| `skill_budget` | model-invoked skill descriptions stay within 560 words; the router names every typed skill | diff |  |  | edit the skill above: shorten its description, set `disable-model-invocation: true`, or route it in .claude/skills/axonn/SKILL.md |
| `package_tests` | a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`) | diff |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `product_tests` | framework form, keyed, sync reason; a test.ceiling overflow is reported (`testing/FR-011`..`FR-015`) | diff |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `quarantine` | quarantine tags are owned and dated; the cap is reported (`testing/FR-050`) | whole |  |  | edit fix the test above, drop its tag |
| `flow_steps` | every step name a flow held still resolves (`agents/FR-544`) | whole |  |  | edit add the `was:` or `retire` the report names |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | diff |  |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `test_put_env` | a test declares its config and OS env, never `put_env` (`testing/FR-039`, `FR-049`) | diff |  |  | edit each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1 |
| `journey_acts` | a smoke journey holds an act that needs a browser, and each client hook is named by one (`verification/FR-062`) | diff | `compile` |  | edit the journey above: `needs: :browser` on the act that does, or `hooks: [...]` naming the hook |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | diff | `compile` |  | edit the action above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | diff | `compile` |  | edit each file:line above: compute the expected value without the action |
| `domain_graph` | no forbidden context edge; an edge past its baseline is reported (`verification/FR-043`) | diff | `compile` |  | edit the forbidden edge above: call the export; a reported edge is recorded with `--write-baseline --allow-raise` |
| `reference_layers` | no relationship points to a higher layer (`platform/FR-032`) | diff | `compile` |  | edit the relationship above: invert it, or hold the id as data |
| `context_exports` | names only exports; a list off its ceiling is reported (`platform/FR-003`) | diff | `compile` |  | edit the reference above: name an export, or list it in ops/contexts.exs |
| `boundary_opt_outs` | boundary opt-outs past an app's row are reported (`verification/FR-057`) | diff | `compile` |  | edit the module above: declare its Boundary `deps:` and `exports:` instead |
| `boundary.packages` | each package compiles with warnings as errors, and every project runs the boundary compiler (`verification/FR-089`, `FR-090`) | diff | `compile` |  | edit the module above: put it in a boundary, or give the project an exemption row |
| `package_surface` | stale API/DSL docs fail; unused exports/options, data logic, env reads, kit calls reported (`platform/FR-040`..`FR-042`, `FR-061`, `FR-063`, `testing/FR-055`) | diff |  |  | edit the export, option or read above: use, hide or delete it |
| `rule_tests` | tests enforcing a declaration rule from outside are reported (`testing/FR-085`) | diff |  |  | edit the rule above: move it into its DSL's verifier, or its row in ops/baselines/rule_tests.tsv |
| `effects.check` | external calls and after-commit enqueues from a resource change past the allowance (`platform/FR-023`) | whole | `compile` |  | edit each file:line above: declare it in the resource's `effects`; drop stale baseline lines |
| `axonn.observability.check` | every metric name reads back to a declaration; ports go through their door (`observability/FR-002`) | whole | `compile` |  | edit each name or file:line above: name a declared target, or call the port via `Binding.call/3` |
| `lint.max_runs` | a bare `max_runs:` literal past its ceiling is reported (`verification/FR-019`) | diff | `compile` |  | edit each file:line above: drop the literal or state its reason in a comment |
| `lint.untested_actions` | untested write actions stay within a ceiling (`testing/FR-077`) | diff | `compile` |  | edit each action above: test it |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | diff | `compile` |  | run `mix usage_rules.sync --yes`; `mix fix` runs it |
| `ash_codegen` | touched projects' snapshots and migrations match their resources (`platform/FR-047`) | diff | `compile` |  | edit the resource above, or run `mix ash.codegen <name>` with the project's domains and paths |
| `migrations.check` | an added platform migration leaves the schema usable by the serving release (`deployment/FR-072`) | diff | `compile` |  | edit the migration above: expand now and contract in a later deploy, or mark the contracting migration `@contraction true` |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` |  | run `mix openspec.ash.sync`; `mix fix` runs it |

`mix prepush`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  |  | edit the file and line the compiler above |
| `packages compile alone` | kernel packages and the starter product compile alone (`agents/FR-440`, `platform/FR-004`, `platform/FR-065`) | whole |  |  | edit the package file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  |  | run `mix deps.unlock --unused` |
| `format` | the formatter would change nothing | whole |  |  | run `mix format` |
| `assets.stale` | built bundles are newer than their sources | whole | `compile` |  | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build` |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | whole | `compile` |  | run `cd apps/axonn && mix design.vendor_tailwind` |
| `app_release` | the committed platform release matches its packages | whole | `compile` |  | run `cd apps/axonn && mix axonn.app_release` |
| `design.lint` | design-system rules; the studio and kit ceilings are reported | whole | `compile` |  | edit each file:line above; a ceiling overflow is reported and needs no edit |
| `lint.comments` | comments state what is true now, never history | whole | `compile` |  | edit each file:line above: delete the comment or say what is true now |
| `lint.template_comments` | base-template comments speak about the application | whole | `compile` |  | edit each file:line above: rewrite as a one-line rule, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | whole | `compile` |  | run `cd apps/axonn_web && MIX_ENV=dev mix gettext.extract --merge` |
| `canvas_editor` | the editor engine's own node tests | whole |  |  | edit the failing test above, under apps/axonn_web/assets/canvas-editor/ |
| `source_rules` | the rules about source text (`testing/FR-026`) | whole | `compile` | security | edit each file:line above, or permit it in its rule |
| `shellcheck` | shell scripts pass shellcheck at warning severity | whole |  |  | edit each file:line shellcheck printed above |
| `ansible_lint` | the Ansible tree passes ansible-lint, production profile | whole |  |  | edit each file:line above |
| `prewarm_lock` | the prebuilt dependency lock is the one the host's build leaves unchanged (`design/FR-179`) | whole |  |  | run `mix lagrange_gen.prewarm.lock --write` |
| `skill_budget` | model-invoked skill descriptions stay within 560 words; the router names every typed skill | whole |  |  | edit the skill above: shorten its description, set `disable-model-invocation: true`, or route it in .claude/skills/axonn/SKILL.md |
| `package_tests` | a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`) | whole |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `product_tests` | framework form, keyed, sync reason; a test.ceiling overflow is reported (`testing/FR-011`..`FR-015`) | whole |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `quarantine` | quarantine tags are owned and dated; the cap is reported (`testing/FR-050`) | whole |  |  | edit fix the test above, drop its tag |
| `flow_steps` | every step name a flow held still resolves (`agents/FR-544`) | whole |  |  | edit add the `was:` or `retire` the report names |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | whole |  |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `test_put_env` | a test declares its config and OS env, never `put_env` (`testing/FR-039`, `FR-049`) | whole |  |  | edit each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1 |
| `journey_acts` | a smoke journey holds an act that needs a browser, and each client hook is named by one (`verification/FR-062`) | whole | `compile` |  | edit the journey above: `needs: :browser` on the act that does, or `hooks: [...]` naming the hook |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | whole | `compile` |  | edit the action above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | whole | `compile` |  | edit each file:line above: compute the expected value without the action |
| `domain_graph` | no forbidden context edge; an edge past its baseline is reported (`verification/FR-043`) | whole | `compile` |  | edit the forbidden edge above: call the export; a reported edge is recorded with `--write-baseline --allow-raise` |
| `reference_layers` | no relationship points to a higher layer (`platform/FR-032`) | whole | `compile` |  | edit the relationship above: invert it, or hold the id as data |
| `context_exports` | names only exports; a list off its ceiling is reported (`platform/FR-003`) | whole | `compile` |  | edit the reference above: name an export, or list it in ops/contexts.exs |
| `layers` | wrong-way layer refs past the ceiling fail; new compile-time edges reported (`platform/FR-025`, `FR-046`, `FR-064`) | whole | `compile` |  | edit the reference above: name a lower layer's public module |
| `boundary_opt_outs` | boundary opt-outs past an app's row are reported (`verification/FR-057`) | whole | `compile` |  | edit the module above: declare its Boundary `deps:` and `exports:` instead |
| `boundary.packages` | each package compiles with warnings as errors, and every project runs the boundary compiler (`verification/FR-089`, `FR-090`) | whole | `compile` |  | edit the module above: put it in a boundary, or give the project an exemption row |
| `package_surface` | stale API/DSL docs fail; unused exports/options, data logic, env reads, kit calls reported (`platform/FR-040`..`FR-042`, `FR-061`, `FR-063`, `testing/FR-055`) | whole |  |  | edit the export, option or read above: use, hide or delete it |
| `rule_tests` | tests enforcing a declaration rule from outside are reported (`testing/FR-085`) | whole |  |  | edit the rule above: move it into its DSL's verifier, or its row in ops/baselines/rule_tests.tsv |
| `effects.check` | external calls and after-commit enqueues from a resource change past the allowance (`platform/FR-023`) | whole | `compile` |  | edit each file:line above: declare it in the resource's `effects`; drop stale baseline lines |
| `axonn.observability.check` | every metric name reads back to a declaration; ports go through their door (`observability/FR-002`) | whole | `compile` |  | edit each name or file:line above: name a declared target, or call the port via `Binding.call/3` |
| `lint.max_runs` | a bare `max_runs:` literal past its ceiling is reported (`verification/FR-019`) | whole | `compile` |  | edit each file:line above: drop the literal or state its reason in a comment |
| `lint.untested_actions` | untested write actions stay within a ceiling (`testing/FR-077`) | whole | `compile` |  | edit each action above: test it |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | whole | `compile` |  | run `mix usage_rules.sync --yes` |
| `ash_codegen` | touched projects' snapshots and migrations match their resources (`platform/FR-047`) | whole | `compile` |  | edit the resource above, or run `mix ash.codegen <name>` with the project's domains and paths |
| `migrations.check` | an added platform migration leaves the schema usable by the serving release (`deployment/FR-072`) | whole | `compile` |  | edit the migration above: expand now and contract in a later deploy, or mark the contracting migration `@contraction true` |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` |  | run `mix openspec.ash.sync` |
| `openspec.check` | every OpenSpec and docs process check | whole | `compile` |  | edit what the Fix: line under each failing check above names |
| `sandbox.prewarm_audit` | template, root and npm locks against advisories | whole | `compile` | security | edit the advisory above: bump its lock in range |
| `sobelow` | security findings at medium confidence or above | whole |  | security | edit the finding above; a reviewed false positive gets a row in apps/axonn/SOBELOW-SKIPS.md and its fingerprint in its project's .sobelow-skips |
| `test_system` | the gate tooling's own tests | whole | all above |  | edit the failing test above |
| `affected_platform` | other unpassed tests, graders and due tiers (`testing/FR-003`) | whole | all above | isolation | edit the failing test in the lane log above |
| `affected_product` | unpassed product tests (`testing/FR-003`) | whole | all above | isolation | edit the failing test in the lane log above |
| `package_repeat` | a changed package's suite gives the same outcome under 3 seeds (`testing/FR-009`) | whole | all above |  | edit the test above: rerun it with the seed shown and remove the order it depends on |
| `product_repeat` | the product test files this push changed give the same outcome under 3 seeds (`testing/FR-015`) | whole | all above |  | edit the test above: rerun it with the seed shown and remove the order it depends on |
| `test.quarantine` | the quarantined tests (report) | whole | all above |  | edit the failing test in the lane log above |

`mix openspec.check`:

| Check | Fix |
|---|---|
| change shape | edit each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/ |
| consumers | edit each draft printed above: a `level:` in .openspec.yaml, and at `level: platform` a `## Consumers` section in proposal.md (two consumers, the first a path that exists, `Cost:` and `Escape hatch:`), or `one (incubating)` |
| openspec validate | edit the change file and line `openspec validate --all` printed above |
| openspec.ids.check | edit the colliding id printed above in the open change; `mix openspec.id.next` gives a free one |
| openspec.status.check | edit each change printed above: its status in tasks.md must match its ticked tasks |
| openspec.evidence --check | edit each tasks.md line printed above: a Fault-injection and Caught-by pair, a mutate record, or `{no-behavior: reason}` |
| openspec.hygiene --check | run `mix openspec.hygiene` |
| mutants.check | edit each record printed above: rerun its `mix mutate --record` or kill the surviving mutant |
| contract test location | edit each contract test printed above: move it to the path it names |
| change files | edit each file printed above: delete it, or move it under contract/ or evidence/ |
| pending graders | edit each grader printed above: name an unticked task of its change in `pending:`, or drop the tag |
| scenario links | edit each finding printed above: key a test by the scenario id, or fix the key's module or function; an unlinked scenario may take a row in ops/baselines/unlinked_scenarios.baseline |
| spec bytes | edit each spec printed above only if you want it shorter; `mix gatehouse.openspec.bytes --write` lowers rows |
| archive index | run `mix gatehouse.openspec.archive_index --write` |
| archive binaries | edit each file printed above: record it in its change's evidence/README.md with the revision that holds it, then delete it |
| obligation lock | edit each requirement printed above: restore its obligation, or run `mix gatehouse.openspec.lock --write` in the same commit when the change means it |
| spec refs | edit each ref printed above: point it at the module or file that exists now, or drop it; a name absent on purpose takes a row in ops/baselines/spec_refs.baseline |
| docs.refs | edit each doc line printed above: point the reference at code that exists |
| docs.links | edit each doc line printed above: point the link at a file and anchor that exist |
| archived scenarios promoted | edit each finding above: `mix fix` for a rename, else a row in openspec/promoted.tsv |
| tier table | run `mix openspec.check --write-tier-table` |
| debugging doc | edit docs/agents/debugging.md where it no longer matches the code printed above |
| gates.check | run `mix gates.check --write` |
| docs.rules | edit each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)` |
| bookkeeping.attributes | edit `.gitattributes`: give each file printed above the `merge=bookkeeping` attribute |

`mix gatehouse.run nightly`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `test.properties` | every property at the nightly run count (`verification/FR-019`) | whole |  |  | edit the property above: rerun it with the seed shown |

`mix gatehouse.run live`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `test.live` | the tests that call the real agent CLI | whole |  |  | edit the failing test in the lane log above |
<!-- gates:end -->

### Commit

- **`precommit` checks the product, on every commit.** Each step is cheap on
  a warm `_build` and guards a defect in the diff.
- **One run reports every failure, each with its fix**
  (`verification/FR-044`): a failed step does not stop the run, a step whose
  prerequisite failed is skipped by name, and the run ends with a table of
  steps, results, seconds and fixes. A message names the file and line to
  edit (`verification/FR-045`).
- **`mix fix` runs the mechanical fixes**: `precommit`'s steps, then each
  failed step's `run` fix, printing the ones that need a person; raising a
  ceiling never is one. `--dry-run` prints the commands.
  (check: ops/test/mix_tasks/gates_test.exs)
- **Steps marked `diff` are scoped to the diff** (a step's `paths:` globs,
  or `Ops.DiffScope` for a step that reads content or narrows its argv;
  `Gatehouse.ChangedFiles`), whole when it cannot be read. `prepush` runs
  every step whole and skips a step that passed on the same tree or one its
  scope ignores the differences of (`verification/FR-069`,
  `_build/prepush.passed`).
- **Only a Claude Code session's commit runs `precommit`**, via the `elixir`
  plugin's hook; `.githooks/` has `commit-msg` and `pre-push`.
- **`test` is not in `precommit`**: it made each commit wait minutes.
- **Every step is a check, never a mutation**: `mix format` or `mix
  deps.unlock --unused` as a step could not fail. (check: ops/test/mix_tasks/openspec_check_wiring_test.exs)
- **No step runs twice on one path** (commit, push, trunk push, loop);
  `openspec_check_wiring_test.exs` fails on a repeat.

### Ratchets

- **A ceiling only reports** (`testing/FR-059`): every ceiling or baseline
  overflow prints a `reported:` finding and the step exits 0; a reviewer
  decides. Rules (a source read, a framework subject, a forbidden domain
  edge) still block. `mix design.lint --write` lowers and prunes
  `studio-surface.ceiling` rows.
- **Ceilings and baselines merge by row key** (`verification/FR-050`,
  `FR-051`): `.gitattributes` gives `*.ceiling` and `ops/baselines/*.tsv` the
  `bookkeeping` driver `mix setup` registers. A ceiling row both sides
  changed adds if a count (ours + theirs - base), else takes each field's
  lower; a baseline row conflicts, its marker naming the re-measure command.

### Push

- **`mix openspec.check` checks the process once per push**: `pre-push`
  runs it for another branch, `prepush` for `main`, and `verify` too.
- **Sobelow runs in `prepush`**; its row above names where a reviewed false
  positive goes.
- **`prepush` runs affected tests** (`testing/FR-003`): `mix test.affected`
  runs the files whose closure key has no recorded pass, beside other steps
  (`testing/FR-072`) on one key snapshot (`testing/FR-073`). `mix test.lanes
  --full` is the whole tree (`testing/FR-004`), run after a change to
  `ops/engine_ports.exs` or `Gatehouse.Tests.Closure`. Seed repeats then take the
  files the push changed; `load-sensitive:` marks one that passed alone under
  its seed and fails nothing (`testing/FR-079`).
- **`prepush` runs the open changes' contract graders and the CI-only tiers
  in one pool** (`mix test.affected --gate`): `mix test.contracts [<change>]`
  a lane per app a `contract.yaml` names; `mix test.tiers` a lane for
  `:integration_reference`, `:integration_caddy` via
  `docker/run-routing-tests.sh`, `:linux_bind_mount` on Linux, naming skips.
- **No gate calls a model**; only `mix test.live` runs `:integration_cli`.
- **`pre-push` unsets git's hook environment** (`GIT_DIR`,
  `GIT_INDEX_FILE`), which would aim the suites' scratch repositories here.
- **A push to `main` needs ssh keepalives**, or it dies silently with exit
  141 during `prepush`: `GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o
  ServerAliveCountMax=200"`, then `git rev-list --count origin/main..HEAD`
  is 0.

### Host build

The step `prewarm_lock` fails a template, `mise.toml` or `prewarm-build.sh`
change until `mix lagrange_gen.prewarm.lock --write` regenerates the sandbox
image's lock (`design/FR-179`). On the host, `axonn-as` runs a command as
another account (the build account for a checkout and its release), and a
path the build account does not own fails the rehearsal naming it.

The rehearsal is `molecule test -s push_deploy`, run by hand and not in
`precommit` (`deployment/FR-078`). Its data is the sanitized export that
`axonn-rehearsal-export`, in the `backups` role once
`axonn_rehearsal_recipient` is set, leaves as
`/var/lib/axonn/rehearsal/latest.dump.age` by running
`Axonn.Release.rehearsal_export/1` on a scratch restore (`deployment/FR-085`).

### Lanes

- **The suites run side by side, the app suites in partitions**, each lane
  its own `mix test`, Postgres container and `TMPDIR`, ports hashed from
  `MIX_TEST_PARTITION`. `AXONN_TEST_PARTITIONS` sets the partitions (default
  4), `AXONN_TEST_LANES` and `AXONN_TEST_CASES` the lanes and their shared
  cases at once (default 0.5 and 1.5 per scheduler). `mix test.lanes` runs
  every suite so; up to ten failed tests rerun alone, flaky if they pass.
- **`:machine_global` has its own `prepush` lanes**, started first:
  `apps/axonn` with and without `machine_global:true`
  (`AXONN_MACHINE_GLOBAL`), `apps/axonn_web` with `AXONN_REQUIRE_BROWSER`,
  `AXONN_A11Y` and `AXONN_SOAK`, and every other app and package with a
  `test/test_helper.exs` (`base_lanes/0`, `partitioned/2` in `mix.exs`). A
  selected test file under no lane fails the step.
- **Each app runs its own `test` alias in its own directory** with
  `--suite-dir`, one shell-out and log per lane.
- **`apps/axonn_web`'s `test` builds assets only when needed**: `mix
  axonn_web.test.assets` builds when a bundle is stale or a browser test is
  selected. `mix setup` fetches npm and `chromium-headless-shell`; `mix
  test` never downloads. (check: apps/axonn_web/test/mix/assets_step_test.exs)
- **The build lock is keyed on the path string**: the two apps share one
  `_build`; worktrees that symlink one collide, so clone it with `cp -Rc`.

### Loop

- **`verify` is the agent loop's gate 30**: `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check`,
  `openspec.check`. Gate 10 compiles; gate 50 (`verify.change`) runs the
  scoped suites.
