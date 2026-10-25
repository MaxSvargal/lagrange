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

Compiler warnings are failures. An unexpected migration is a spec
violation.

## Which gate runs what

`Ops.Gates` (`ops/lib/gates.ex`) names the steps, their prerequisites, their
diff scope and their fixes. The table below is generated from it: `mix gates.check` fails when the two differ or when a step
declares no fix, and `mix gates.check --write` regenerates it.

<!-- gates:start -->
`mix precommit`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  |  | edit the file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  |  | run `mix deps.unlock --unused`; `mix fix` runs it |
| `format` | the formatter would change nothing | diff |  |  | run `mix format`; `mix fix` runs it |
| `frozen corpus` | nothing under docs/legacy/ changed | whole |  | security | run `git restore --source=HEAD --staged --worktree docs/legacy` |
| `assets.stale` | built bundles are newer than their sources | diff | `compile` |  | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build`; `mix fix` runs it |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | diff | `compile` |  | run `cd apps/axonn && mix design.vendor_tailwind`; `mix fix` runs it |
| `design.lint` | design-system rules; the studio and kit ceilings are reported | diff | `compile` |  | edit each file:line above; a ceiling overflow is reported and needs no edit |
| `lint.comments` | comments state what is true now, never history | diff | `compile` |  | edit each file:line above: delete the comment or say what is true now |
| `lint.template_comments` | base-template comments speak about the application | diff | `compile` |  | edit each file:line above: rewrite as a one-line rule, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | diff | `compile` |  | run `cd apps/axonn_web && mix gettext.extract --merge`; `mix fix` runs it |
| `canvas_editor` | the editor engine's own node tests | diff |  |  | edit the failing test above, under packages/canvas-editor/ |
| `source_rules` | the rules about source text (`testing/FR-026`) | diff | `compile` | security | edit each file:line above, or permit it in its rule |
| `shellcheck` | shell scripts pass shellcheck at warning severity | diff |  |  | edit each file:line shellcheck printed above |
| `ansible_lint` | the Ansible tree passes ansible-lint at the production profile | diff |  |  | edit each file:line ansible-lint printed above |
| `skill_budget` | model-invoked skill descriptions stay within 560 words; the router names every typed skill | diff |  |  | edit the skill above: shorten its description, set `disable-model-invocation: true`, or name it in .claude/skills/axonn/SKILL.md |
| `package_tests` | a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`) | diff |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `product_tests` | framework form, keyed, sync reason; a test.ceiling overflow is reported (`testing/FR-011`..`FR-015`) | diff |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `quarantine` | quarantine tags are owned and dated; the cap is reported (`testing/FR-050`) | whole |  |  | edit fix the test above, drop its tag |
| `flow_steps` | every step name a flow held still resolves (`agents/FR-544`) | whole |  |  | edit add the `was:` or `retire` the report names |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | diff |  |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `test_put_env` | a test declares its config and OS env, never `put_env` (`testing/FR-039`, `testing/FR-049`) | diff |  |  | edit each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1 |
| `journey_acts` | a smoke journey holds an act that needs a browser, and each client hook is named by one (`verification/FR-062`) | diff | `compile` |  | edit the journey above: `needs: :browser` on the act that does, or `hooks: [...]` naming the hook |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | diff | `compile` |  | edit the action above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | diff | `compile` |  | edit each file:line above: compute the expected value without the action |
| `domain_graph` | no forbidden context edge; an edge past its baseline is reported (`verification/FR-043`) | diff | `compile` |  | edit the forbidden edge above: call the export; a reported edge is recorded with `--write-baseline --allow-raise` |
| `reference_layers` | no relationship points to a higher layer (`platform/FR-032`) | diff | `compile` |  | edit the relationship above: invert it, or hold the id as data |
| `context_exports` | names only exports; a list off its ceiling is reported (`platform/FR-003`) | diff | `compile` |  | edit the reference above: name an export, or list it in ops/contexts.exs |
| `boundary_opt_outs` | boundary opt-outs past an app's row are reported (`verification/FR-057`) | diff | `compile` |  | edit the module above: declare its Boundary `deps:` and `exports:` instead |
| `package_surface` | a package's unused exports and options, logic as data, stray env reads and kit calls off its surface are reported (`platform/FR-040`..`FR-042`, `testing/FR-055`) | diff |  |  | edit the export, option or read above: use, hide or delete it |
| `rule_tests` | test files that enforce a declaration rule from outside are reported against their baseline (`testing/FR-085`) | diff |  |  | edit the rule above: move it into its DSL's verifier, or add or remove its row in ops/baselines/rule_tests.tsv |
| `effects.check` | external calls and after-commit enqueues from a resource change past the allowance (`platform/FR-023`) | whole | `compile` |  | edit each file:line above: declare it in the resource's `effects`; drop stale baseline lines |
| `axonn.observability.check` | every metric name reads back to a declaration; ports go through their door (`observability/FR-002`) | whole | `compile` |  | edit each name or file:line above: name a declared target, or call the port through `Binding.call/3` |
| `lint.max_runs` | a bare `max_runs:` literal past its ceiling is reported (`verification/FR-019`) | diff | `compile` |  | edit each file:line above: drop the literal or state its reason in a comment |
| `lint.untested_actions` | untested write actions stay within a ceiling (`testing/FR-077`) | diff | `compile` |  | edit each action above: test it |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | diff | `compile` |  | run `mix usage_rules.sync --yes`; `mix fix` runs it |
| `ash_codegen` | each touched project's snapshots and migrations match its resources (`platform/FR-047`) | diff | `compile` |  | edit the resource above, or run `mix ash.codegen <name>` with the project's `--domains`, `--snapshot-path`, `--migration-path` |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` |  | run `mix openspec.ash.sync`; `mix fix` runs it |

`mix prepush`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  |  | edit the file and line the compiler above |
| `packages compile alone` | each kernel package compiles outside the umbrella (`agents/FR-440`, `platform/FR-004`) | whole |  |  | edit the package file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  |  | run `mix deps.unlock --unused` |
| `format` | the formatter would change nothing | whole |  |  | run `mix format` |
| `frozen corpus` | nothing under docs/legacy/ changed | whole |  | security | run `git restore --source=HEAD --staged --worktree docs/legacy` |
| `assets.stale` | built bundles are newer than their sources | whole | `compile` |  | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build` |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | whole | `compile` |  | run `cd apps/axonn && mix design.vendor_tailwind` |
| `design.lint` | design-system rules; the studio and kit ceilings are reported | whole | `compile` |  | edit each file:line above; a ceiling overflow is reported and needs no edit |
| `lint.comments` | comments state what is true now, never history | whole | `compile` |  | edit each file:line above: delete the comment or say what is true now |
| `lint.template_comments` | base-template comments speak about the application | whole | `compile` |  | edit each file:line above: rewrite as a one-line rule, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | whole | `compile` |  | run `cd apps/axonn_web && mix gettext.extract --merge` |
| `canvas_editor` | the editor engine's own node tests | whole |  |  | edit the failing test above, under packages/canvas-editor/ |
| `source_rules` | the rules about source text (`testing/FR-026`) | whole | `compile` | security | edit each file:line above, or permit it in its rule |
| `shellcheck` | shell scripts pass shellcheck at warning severity | whole |  |  | edit each file:line shellcheck printed above |
| `ansible_lint` | the Ansible tree passes ansible-lint at the production profile | whole |  |  | edit each file:line ansible-lint printed above |
| `skill_budget` | model-invoked skill descriptions stay within 560 words; the router names every typed skill | whole |  |  | edit the skill above: shorten its description, set `disable-model-invocation: true`, or name it in .claude/skills/axonn/SKILL.md |
| `package_tests` | a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`) | whole |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `product_tests` | framework form, keyed, sync reason; a test.ceiling overflow is reported (`testing/FR-011`..`FR-015`) | whole |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `quarantine` | quarantine tags are owned and dated; the cap is reported (`testing/FR-050`) | whole |  |  | edit fix the test above, drop its tag |
| `flow_steps` | every step name a flow held still resolves (`agents/FR-544`) | whole |  |  | edit add the `was:` or `retire` the report names |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | whole |  |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `test_put_env` | a test declares its config and OS env, never `put_env` (`testing/FR-039`, `testing/FR-049`) | whole |  |  | edit each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1 |
| `journey_acts` | a smoke journey holds an act that needs a browser, and each client hook is named by one (`verification/FR-062`) | whole | `compile` |  | edit the journey above: `needs: :browser` on the act that does, or `hooks: [...]` naming the hook |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | whole | `compile` |  | edit the action above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | whole | `compile` |  | edit each file:line above: compute the expected value without the action |
| `domain_graph` | no forbidden context edge; an edge past its baseline is reported (`verification/FR-043`) | whole | `compile` |  | edit the forbidden edge above: call the export; a reported edge is recorded with `--write-baseline --allow-raise` |
| `reference_layers` | no relationship points to a higher layer (`platform/FR-032`) | whole | `compile` |  | edit the relationship above: invert it, or hold the id as data |
| `context_exports` | names only exports; a list off its ceiling is reported (`platform/FR-003`) | whole | `compile` |  | edit the reference above: name an export, or list it in ops/contexts.exs |
| `layers` | no wrong-way layer reference above the ceiling (`platform/FR-025`, `platform/FR-046`) | whole | `compile` |  | edit the reference above: name a lower layer's public module |
| `boundary_opt_outs` | boundary opt-outs past an app's row are reported (`verification/FR-057`) | whole | `compile` |  | edit the module above: declare its Boundary `deps:` and `exports:` instead |
| `package_surface` | a package's unused exports and options, logic as data, stray env reads and kit calls off its surface are reported (`platform/FR-040`..`FR-042`, `testing/FR-055`) | whole |  |  | edit the export, option or read above: use, hide or delete it |
| `rule_tests` | test files that enforce a declaration rule from outside are reported against their baseline (`testing/FR-085`) | whole |  |  | edit the rule above: move it into its DSL's verifier, or add or remove its row in ops/baselines/rule_tests.tsv |
| `effects.check` | external calls and after-commit enqueues from a resource change past the allowance (`platform/FR-023`) | whole | `compile` |  | edit each file:line above: declare it in the resource's `effects`; drop stale baseline lines |
| `axonn.observability.check` | every metric name reads back to a declaration; ports go through their door (`observability/FR-002`) | whole | `compile` |  | edit each name or file:line above: name a declared target, or call the port through `Binding.call/3` |
| `lint.max_runs` | a bare `max_runs:` literal past its ceiling is reported (`verification/FR-019`) | whole | `compile` |  | edit each file:line above: drop the literal or state its reason in a comment |
| `lint.untested_actions` | untested write actions stay within a ceiling (`testing/FR-077`) | whole | `compile` |  | edit each action above: test it |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | whole | `compile` |  | run `mix usage_rules.sync --yes` |
| `ash_codegen` | each touched project's snapshots and migrations match its resources (`platform/FR-047`) | whole | `compile` |  | edit the resource above, or run `mix ash.codegen <name>` with the project's `--domains`, `--snapshot-path`, `--migration-path` |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` |  | run `mix openspec.ash.sync` |
| `openspec.check` | every OpenSpec and docs process check | whole | `compile` |  | edit what the Fix: line under each failing check above names |
| `sandbox.prewarm_audit` | the generated apps' template lock against OSV | whole | `compile` | security | edit the advisory above: bump the template lock in range |
| `sobelow` | security findings at medium confidence or above | whole |  | security | edit the finding above; a reviewed false positive gets a row in apps/axonn/SOBELOW-SKIPS.md and its fingerprint in apps/axonn/.sobelow-skips |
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
- **One run reports every failure, each with its fix.** A failed step does
  not stop the run; a step whose prerequisite failed is skipped, naming it;
  the run ends with the table of steps, results, seconds and fixes, then
  exits non-zero (`verification/FR-044`). A step's message names
  the file and line to edit (`verification/FR-045`).
- **`mix fix` runs the mechanical fixes.** It runs `precommit`'s steps, then
  each failed step's `run` fix, and prints the fixes that need a person. Raising a ceiling is never a
  mechanical fix. `--dry-run` prints the commands. (check: apps/axonn/test/mix_tasks/gates_test.exs)
- **Steps marked `diff` are scoped to the diff** (`Ops.DiffScope`, fed
  by `Gatehouse.ChangedFiles`); when the diff cannot be read, a step runs whole.
  `prepush` runs every step whole; a rerun skips a step that passed on the
  same working tree, or on one whose differences its scope skips
  (`verification/FR-069`, `_build/prepush.passed`).
- **Only a Claude Code session's commit runs `precommit`**, via the `elixir`
  plugin's hook; `.githooks/` has `commit-msg` and `pre-push`.
- **`test` is not in `precommit`:** the suite made each commit wait minutes.
- **Every step is a check, never a mutation.** `mix format` and `mix
  deps.unlock --unused` rewrite the tree and exit 0, so as steps they cannot
  fail. (check: apps/axonn/test/mix_tasks/openspec_check_wiring_test.exs)
- **No step runs twice on one path** (commit, push, trunk push, loop);
  `openspec_check_wiring_test.exs` fails on a repeat.

### Ratchets

- **A ceiling only reports** (`testing/FR-059`). Every ceiling
  and baseline overflow, in every gate, is printed as a `reported:` finding and the step exits 0; a reviewer reads the
  findings and decides. `mix design.lint --write` lowers and prunes
  `studio-surface.ceiling` rows. Rules, such as a source read, a framework
  subject or a forbidden domain edge, still block. A raised row needs no
  trailer.
- **Ceilings and baselines merge by row key** (`verification/FR-050`,
  `FR-051`). `.gitattributes` gives every `*.ceiling` and
  `ops/baselines/*.tsv` the `bookkeeping` driver, which `mix setup`
  registers. A ceiling row both sides changed adds if it is a count (ours +
  theirs - base), else takes the lower of each field; a baseline row both sides changed conflicts, and its marker names
  the command that re-measures it.

### Push

- **`mix openspec.check` checks the process, once per push**: each check in
  its table above. `.githooks/pre-push` runs it for a push to any other
  branch, `prepush` for a push to `main`, and `verify` too.
- **Sobelow runs in `prepush`**; its row above names where a reviewed false
  positive goes.
- **`prepush` runs affected tests** (`testing/FR-003`): `mix
  test.affected` runs the test files whose closure key has no recorded pass,
  beside other steps (`testing/FR-072`) on one key snapshot
  (`testing/FR-073`). `mix test.lanes --full` is the whole tree (`testing/FR-004`),
  the run after a change to `ops/ports.exs` or `Gatehouse.Tests.Closure`. The seed
  repeats follow the suites and take only the test files the push changed;
  `load-sensitive:` names a test that passed alone under its seed, and fails
  nothing (`testing/FR-079`).
- **`prepush` runs every open change's contract graders and the CI-only
  tiers in the same pool** (`mix test.affected --gate`). `mix
  test.contracts [<change>]` gives a lane per app its `contract.yaml` names;
  `mix test.tiers` gives
  `:integration_reference` a lane, runs
  `:integration_caddy` via `docker/run-routing-tests.sh` and
  `:linux_bind_mount` on Linux, naming skips.
- **No gate calls a model**; only `mix test.live` runs `:integration_cli`.
- **`pre-push` unsets git's hook environment** (`GIT_DIR`,
  `GIT_INDEX_FILE`), which would point the suites' temporary repositories at
  this one.
- **A push to `main` needs ssh keepalives**, or it dies with exit 141 and no
  error while `prepush` runs. Push with `GIT_SSH_COMMAND="ssh -o
  ServerAliveInterval=20 -o ServerAliveCountMax=200"`, then check that `git
  rev-list --count origin/main..HEAD` is 0.

### Lanes

- **The suites run side by side, the two app suites in partitions.** Each
  lane is its own `mix test` with its own Postgres container, its own
  `TMPDIR`, and ports hashed from `MIX_TEST_PARTITION`.
  `AXONN_TEST_PARTITIONS` sets the partition count (default 4) and
  `AXONN_TEST_LANES` the lanes at once (default half the schedulers), each
  at half the schedulers' `max_cases`. MEASURED 2026-10-14: `apps/axonn`
  7499 tests in 414s against 1138s unpartitioned, `apps/axonn_web` 3204 in
  361s against 720s. `mix test.lanes` runs every suite in these lanes.
  Then a red lane's failed tests, up to ten, rerun alone; one that passes
  is printed as flaky.
- **`:machine_global` has its own `prepush` lanes**, started first:
  `apps/axonn` with `--exclude machine_global:true` and with `--only
  machine_global:true` (`AXONN_MACHINE_GLOBAL` set), `apps/axonn_web` with
  `AXONN_REQUIRE_BROWSER`, `AXONN_A11Y` and `AXONN_SOAK`, and every other app
  and package with a `test/test_helper.exs` (`base_lanes/0` and
  `partitioned/2` in `mix.exs`). A selected test file under no lane fails
  the step naming it.
- **Each app runs its own `test` alias, in its own directory**, with
  `--suite-dir`; `prepush` shells out once per lane, with a log per lane.
- **`apps/axonn_web`'s `test` builds assets only when the run needs them**:
  `mix axonn_web.test.assets` builds when a bundle is stale or the run
  selects a browser test. `mix setup` fetches the npm tree and
  `chromium-headless-shell`; `mix test` never downloads. (check:
  apps/axonn_web/test/mix/assets_step_test.exs)
- **The build lock is keyed on the path string.** The two apps share one
  `_build` safely; worktrees that symlink one `_build` collide, so clone it
  with `cp -Rc`.

### Loop

- **`verify` is the agent loop's gate 30**: `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check` and
  `openspec.check`. Gate 10 compiles; gate 50 (`verify.change`) runs the
  scoped suites. `mix mutate` is in no gate.
- **Each path's median, MEASURED 2026-09-26** (load average 16 for the
  after column, an upper bound):

  | path | before | after |
  | --- | --- | --- |
  | `precommit`, clean tree | 10.07s | 2.07s |
  | pre-push, other branch | 13.42s | 5.18s |
  | pre-push to `main`, before `prepush` | 6.49s | 5.38s |
  | loop 10, compile | 1.53s | 2.00s |
  | loop 20, derived write | 2.22s | 1.55s |
  | loop 30, `verify` | 5.77s | 8.19s (6.61s of it `openspec.check` under load) |
  | loop 50, `verify.change`, no app touched | 1.55s | 1.40s |
