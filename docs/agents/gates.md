# Gates

The steps are the aliases in `mix.exs`; this page is why they sit where they do.

## Tiers

| Tier | Runs | What |
|---|---|---|
| T0 | every iteration | `mix precommit`, `mix openspec.ash.sync --check` |
| T1 | every iteration | tests scoped to touched domains, properties at low `max_runs` |
| — | on demand | `mix mutate`, fault injection on the logic the iteration authored; never in a gate (`testing.md`) |
| T2 | per change | tenancy + policy matrices, `mix ash.codegen --check`, contract snapshots, browser journeys for the user-visible flows the change touches |
| T3 | per change | `mix openspec.ash.verify --strict`; LLM evaluator on prose residue only |
| T4 | pre-merge | trial merge with main, re-run T2 |
| — | nightly | full properties, fuzzing, chaos, soak |
| — | weekly | fault-injection audit, escape rate, judge calibration |

Compiler warnings are failures. An unexpected migration is a specification
violation, not a routine regeneration.

## Which gate runs what

`Ops.Gates` (`ops/lib/gates.ex`) names the steps, their prerequisites, their
diff scope and their fixes; this is why they sit where they do
(`check-the-product-at-commit-and-the-process-at-push`). The table below is
generated from it: `mix gates.check` fails when the two differ or when a step
declares no fix, and `mix gates.check --write` regenerates it.

<!-- gates:start -->
`mix precommit`:

| Step | Checks | Scope | Needs | Fix |
|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  | edit the file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  | run `mix deps.unlock --unused`; `mix fix` runs it |
| `format` | the formatter would change nothing | diff |  | run `mix format`; `mix fix` runs it |
| `frozen corpus` | nothing under docs/legacy/ changed | whole |  | run `git restore --source=HEAD --staged --worktree docs/legacy` |
| `assets.stale` | built bundles are newer than their sources | diff | `compile` | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build`; `mix fix` runs it |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | diff | `compile` | run `cd apps/axonn && mix design.vendor_tailwind`; `mix fix` runs it |
| `design.lint` | design-system rules and the studio and kit ceilings | diff | `compile` | edit each file:line above; for a ceiling, shrink the file or raise its row in apps/axonn_web/studio-surface.ceiling with a reason |
| `lint.comments` | comments state what is true now, never history | diff | `compile` | edit each file:line above: delete the comment or say what is true now; history goes in the OpenSpec change |
| `lint.template_comments` | base-template comments speak about the application | diff | `compile` | edit each file:line above: rewrite as a one-line rule for the application, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | diff | `compile` | run `cd apps/axonn_web && mix gettext.extract --merge`; `mix fix` runs it |
| `canvas_editor` | the editor engine's own node tests | diff |  | edit the failing test above, under packages/canvas-editor/ |
| `source_rules` | the rules about source text (`testing/FR-026`) | diff | `compile` | edit each file:line above, or permit it in its rule |
| `package_tests` | a framework package's tests stay standalone, keyed, unhurried and under its test.ceiling (`testing/FR-006` to `FR-010`) | diff |  | edit each file:line above; raise test.ceiling only with a `Ratchet-Raise:` trailer |
| `product_tests` | framework form, keyed, no sleep, sync reason, under test.ceiling (`testing/FR-011`..`FR-015`) | diff |  | edit each file:line above; raise test.ceiling only with a `Ratchet-Raise:` trailer |
| `quarantine` | a quarantine tag has an owner, a date under 14 days and a place under the ceiling (`testing/FR-050`) | whole |  | edit each test above: fix it and remove the tag; a tag with no owner or date, or over 14 days old, fails |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | diff |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | diff | `compile` | edit the action above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | diff | `compile` | edit each file:line above: compute the expected value without the action |
| `domain_graph` | no context edge past its baseline or a forbidden rule (`verification/FR-043`) | diff | `compile` | edit the edge above: call the export; a raise is the script's `--write-baseline --allow-raise` and a reason |
| `reference_layers` | no relationship points to a higher layer (`platform/FR-032`) | diff | `compile` | edit the relationship above: invert it, or hold the id as data |
| `context_exports` | names only exports, each list at its ceiling (`platform/FR-003`) | diff | `compile` | edit the reference above: name an export, or list it in ops/contexts.exs |
| `boundary_opt_outs` | no app has more boundary opt-outs than its row (`verification/FR-057`) | diff | `compile` | edit the module above: declare its Boundary `deps:` and `exports:` instead |
| `package_surface` | a package's exports and options have consumers; no logic as data or stray env read (`platform/FR-040`..`FR-042`) | diff |  | edit the export, option or read above: use, hide or delete it |
| `effects.check` | no external call or after-commit enqueue from a resource change (`platform/FR-023`) | whole | `compile` | edit each file:line above: declare it in the resource's `effects`; drop stale baseline lines |
| `axonn.observability.check` | every metric name reads back to a declaration; ports go through their door (`observability/FR-002`) | whole | `compile` | edit each name or file:line above: name a declared target, or call the port through `Binding.call/3` |
| `lint.max_runs` | a `max_runs:` literal states its reason (`verification/FR-019`) | diff | `compile` | edit each file:line above: drop the literal or state its reason in a comment |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | diff | `compile` | run `mix usage_rules.sync --yes`; `mix fix` runs it |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` | run `mix openspec.ash.sync`; `mix fix` runs it |

`mix prepush`:

| Step | Checks | Scope | Needs | Fix |
|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  | edit the file and line the compiler above |
| `test_system` | the gate tooling's own tests | whole | `compile` | edit the failing test above |
| `packages compile alone` | each kernel package compiles outside the umbrella (`agents/FR-440`, `platform/FR-004`) | whole |  | edit the package file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  | run `mix deps.unlock --unused` |
| `format` | the formatter would change nothing | whole |  | run `mix format` |
| `frozen corpus` | nothing under docs/legacy/ changed | whole |  | run `git restore --source=HEAD --staged --worktree docs/legacy` |
| `assets.stale` | built bundles are newer than their sources | whole | `compile` | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build` |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | whole | `compile` | run `cd apps/axonn && mix design.vendor_tailwind` |
| `design.lint` | design-system rules and the studio and kit ceilings | whole | `compile` | edit each file:line above; for a ceiling, shrink the file or raise its row in apps/axonn_web/studio-surface.ceiling with a reason |
| `lint.comments` | comments state what is true now, never history | whole | `compile` | edit each file:line above: delete the comment or say what is true now; history goes in the OpenSpec change |
| `lint.template_comments` | base-template comments speak about the application | whole | `compile` | edit each file:line above: rewrite as a one-line rule for the application, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | whole | `compile` | run `cd apps/axonn_web && mix gettext.extract --merge` |
| `canvas_editor` | the editor engine's own node tests | whole |  | edit the failing test above, under packages/canvas-editor/ |
| `source_rules` | the rules about source text (`testing/FR-026`) | whole | `compile` | edit each file:line above, or permit it in its rule |
| `package_tests` | a framework package's tests stay standalone, keyed, unhurried and under its test.ceiling (`testing/FR-006` to `FR-010`) | whole |  | edit each file:line above; raise test.ceiling only with a `Ratchet-Raise:` trailer |
| `product_tests` | framework form, keyed, no sleep, sync reason, under test.ceiling (`testing/FR-011`..`FR-015`) | whole |  | edit each file:line above; raise test.ceiling only with a `Ratchet-Raise:` trailer |
| `quarantine` | a quarantine tag has an owner, a date under 14 days and a place under the ceiling (`testing/FR-050`) | whole |  | edit each test above: fix it and remove the tag; a tag with no owner or date, or over 14 days old, fails |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | whole |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | whole | `compile` | edit the action above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | whole | `compile` | edit each file:line above: compute the expected value without the action |
| `domain_graph` | no context edge past its baseline or a forbidden rule (`verification/FR-043`) | whole | `compile` | edit the edge above: call the export; a raise is the script's `--write-baseline --allow-raise` and a reason |
| `reference_layers` | no relationship points to a higher layer (`platform/FR-032`) | whole | `compile` | edit the relationship above: invert it, or hold the id as data |
| `context_exports` | names only exports, each list at its ceiling (`platform/FR-003`) | whole | `compile` | edit the reference above: name an export, or list it in ops/contexts.exs |
| `layers` | no wrong-way layer reference once blocking (`platform/FR-025`) | whole | `compile` | edit the reference above: name a lower layer's public module |
| `boundary_opt_outs` | no app has more boundary opt-outs than its row (`verification/FR-057`) | whole | `compile` | edit the module above: declare its Boundary `deps:` and `exports:` instead |
| `package_surface` | a package's exports and options have consumers; no logic as data or stray env read (`platform/FR-040`..`FR-042`) | whole |  | edit the export, option or read above: use, hide or delete it |
| `effects.check` | no external call or after-commit enqueue from a resource change (`platform/FR-023`) | whole | `compile` | edit each file:line above: declare it in the resource's `effects`; drop stale baseline lines |
| `axonn.observability.check` | every metric name reads back to a declaration; ports go through their door (`observability/FR-002`) | whole | `compile` | edit each name or file:line above: name a declared target, or call the port through `Binding.call/3` |
| `lint.max_runs` | a `max_runs:` literal states its reason (`verification/FR-019`) | whole | `compile` | edit each file:line above: drop the literal or state its reason in a comment |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | whole | `compile` | run `mix usage_rules.sync --yes` |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` | run `mix openspec.ash.sync` |
| `openspec.check` | every OpenSpec and docs process check | whole | `compile` | edit what the Fix: line under each failing check above names |
| `sandbox.prewarm_audit` | the generated apps' template lock against OSV | whole | `compile` | edit the advisory above: bump the template lock in range |
| `sobelow` | security findings at medium confidence or above | whole |  | edit the finding above; a reviewed false positive gets a row in apps/axonn/SOBELOW-SKIPS.md and its fingerprint in apps/axonn/.sobelow-skips |
| `package_repeat` | a changed package's suite gives the same outcome under 3 seeds (`testing/FR-009`) | whole | all above | edit the test above: rerun it with the seed shown and remove the order it depends on |
| `product_repeat` | the product tests this push selects give the same outcome under 3 seeds (`testing/FR-015`) | whole | all above | edit the test above: rerun it with the seed shown and remove the order it depends on |
| `test.affected` | the test files with no recorded pass, in lanes (`testing/FR-003`) | whole | all above | edit the failing test in the lane log above |
| `test.contracts` | every open change's contract graders | whole | all above | edit the failing test in the lane log above |
| `test.tiers` | the tiers no default run includes | whole | all above | edit the failing test in the lane log above |
| `test.quarantine` | the quarantined tests, report-only; never fails (`testing/FR-050`) | whole | all above | edit the failing test in the lane log above |

`mix openspec.check`:

| Check | Fix |
|---|---|
| change shape | edit each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/ |
| consumers | edit each draft printed above: a `level:` in .openspec.yaml, and at `level: platform` a `## Consumers` section in proposal.md (two consumers, the first a path that exists, `Cost:` and `Escape hatch:`), or `one (incubating)` |
| openspec validate | edit the change file and line `openspec validate --all` printed above |
| openspec.ids.check | edit the colliding id printed above in the open change; `mix openspec.id.next` gives a free one |
| openspec.status.check | edit each change printed above: its status in tasks.md must match its ticked tasks |
| openspec.evidence --check | edit each tasks.md line printed above: a Fault-injection and Caught-by pair, a mutate record, or `{no-behavior: reason}` |
| mutants.check | edit each record printed above: rerun its `mix mutate --record` or kill the surviving mutant |
| contract test location | edit each contract test printed above: move it to the path it names |
| pending graders | edit each grader printed above: name an unticked task of its change in `pending:`, or drop the tag |
| docs.refs | edit each doc line printed above: point the reference at code that exists |
| docs.links | edit each doc line printed above: point the link at a file and anchor that exist |
| archived scenarios promoted | edit each archived test printed above: `mix fix` for a rename, else a `# promoted-to:` line |
| tier table | run `mix openspec.check --write-tier-table` |
| debugging doc | edit docs/agents/debugging.md where it no longer matches the code printed above |
| gates.check | run `mix gates.check --write` |
| docs.rules | edit each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)` |
| ratchet raises explained | edit each raise printed above: a `Ratchet-Raise: <file> <path> -- <reason>` trailer on a branch commit |
| ratchet raise counts | edit the ceiling or baseline printed above: shrink it back before raising it again |
| bookkeeping.attributes | edit `.gitattributes`: give each file printed above the `merge=bookkeeping` attribute |
<!-- gates:end -->

### Commit

- **`precommit` checks the product, on every commit.** Each step is cheap on
  a warm `_build` and guards a defect in the diff being written.
- **One run reports every failure, each with its fix.** A failed step does
  not stop the run; a step whose prerequisite failed is reported as skipped
  naming it; the run ends with the table of steps, results, seconds and
  fixes, then exits non-zero (`verification/FR-044`). A step's message names
  the file and line to edit (`verification/FR-045`).
- **`mix fix` runs the mechanical fixes.** It runs `precommit`'s steps, then
  the `run` fix of each failed step, and prints the fixes that need a
  person. Raising a ceiling is never a mechanical fix. `--dry-run` prints
  the commands. (check: apps/axonn/test/mix_tasks/gates_test.exs)
- **The steps marked `diff` are scoped to the diff** (`Axonn.DiffScope`, fed
  by `Axonn.ChangedFiles`); when the diff cannot be read, a step runs whole.
  `prepush` runs every step over the whole tree.
- **Only a Claude Code session's commit runs `precommit`**, through the
  `elixir` plugin's hook; `.githooks/` has only `commit-msg` and `pre-push`.
- **`test` is not in `precommit`:** with the suite in it each commit waited
  about three minutes.
- **Every step is a check, never a mutation.** `mix format` and `mix
  deps.unlock --unused` rewrite the tree and exit 0, so as gate steps they
  cannot fail. (check: apps/axonn/test/mix_tasks/openspec_check_wiring_test.exs)
- **No step runs twice on one path** (commit, non-trunk push, trunk push,
  loop). `openspec_check_wiring_test.exs` fails on a repeat.

### Ratchets

- **Ratchets only fall without a written reason** (`verification/FR-041` to
  `FR-043`). `mix design.lint --write` lowers `studio-surface.ceiling` rows
  and deletes needless ones; a studio file under the header caps needs no
  row. The `domain_graph` step fails an edge new or above
  `ops/baselines/domain_graph.tsv`, naming `--write-baseline`. `commit-msg`
  refuses a staged ceiling or baseline row that rises without a
  `Ratchet-Raise: <path> <row> -- <reason>` trailer or a `# change: <id>`
  annotation; `openspec.check` repeats that over the branch and holds the
  30-day raise count per file in `ops/baselines/ratchet_raises.tsv`.
- **Ceilings and baselines merge by row key** (`verification/FR-050`,
  `FR-051`). `.gitattributes` gives every `*.ceiling` and
  `ops/baselines/*.tsv` the `bookkeeping` driver, which `mix setup`
  registers. A ceiling row both sides changed takes the lower value of each
  field; a baseline row both sides changed conflicts, and its marker names
  the command that re-measures it.

### Push

- **`mix openspec.check` checks the process, once per push**: OpenSpec shape
  and validity, ids, `status:`, evidence, fault-injection records,
  contract-test location, `docs.refs`, `docs.links`, `docs.rules`, archived
  scenario promotion, the tier table in `testing.md`, `debugging.md` and the
  gate table above. `.githooks/pre-push` runs it for a push to any other
  branch, `prepush` for a push to `main`, and `verify` too.
- **`prepush` adds the suites, and only a push to `main` runs it.** Other
  pushes get `openspec.check` alone.
- **Sobelow runs in `prepush`**, failing at medium confidence or above. A
  reviewed false positive is a row in `apps/axonn/SOBELOW-SKIPS.md` and a
  fingerprint in `.sobelow-skips`.
- **`prepush` runs the affected tests** (`testing/FR-003`): `mix
  test.affected` runs each app's test files whose closure key has no
  recorded pass. `mix test.lanes --full` is the whole tree (`testing/FR-004`),
  the run after a change to `ops/ports.exs` or `Ops.TestClosure`.
- **`prepush` runs every open change's contract graders**: `mix
  test.contracts [<change>]`, a lane per app its `contract.yaml` names.
- **`prepush` runs CI-only tiers**: `mix test.tiers` gives
  `:integration_reference` and `:stripe_live` a lane each, runs
  `:integration_caddy` through `docker/run-routing-tests.sh` and
  `:linux_bind_mount` on Linux, naming any it skips.
- **No gate calls a model**: only `mix test.live` runs `:integration_cli`.
- **`pre-push` checks the workflow files first**: GitHub runs no job from a
  workflow file it refuses (`test/repo_drift_test.sh`).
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
  `_build` safely; worktrees that symlink one `_build` do not, so clone it
  with `cp -Rc`. (unenforced)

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
