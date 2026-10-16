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
| `compile` | compiles with warnings as errors | whole |  | edit the file and line the compiler printed above |
| `deps.unlock` | no unused entry in mix.lock | whole |  | run `mix deps.unlock --unused`; `mix fix` runs it |
| `format` | the formatter would change nothing | diff |  | run `mix format`; `mix fix` runs it |
| `frozen corpus` | nothing under docs/legacy/ changed | whole |  | run `git restore --source=HEAD --staged --worktree docs/legacy` |
| `assets.stale` | built bundles are newer than their sources | diff | `compile` | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build`; `mix fix` runs it |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | diff | `compile` | run `cd apps/axonn && mix design.vendor_tailwind`; `mix fix` runs it |
| `design.lint` | design-system rules and the studio and kit ceilings | diff | `compile` | edit each file:line printed above; for a ceiling, shrink the file or raise its row in apps/axonn_web/studio-surface.ceiling with the reason in the commit |
| `lint.comments` | comments state what is true now, never history | diff | `compile` | edit each file:line printed above: delete the comment or say what is true now; history goes in the OpenSpec change |
| `lint.template_comments` | base-template comments speak about the application | diff | `compile` | edit each file:line printed above: rewrite as a one-line rule for the application, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | diff | `compile` | run `cd apps/axonn_web && mix gettext.extract --merge`; `mix fix` runs it |
| `canvas_editor` | the editor engine's own node tests | diff |  | edit the failing test printed above, under packages/canvas-editor/ |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | diff | `compile` | edit the action printed above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | diff | `compile` | edit each file:line printed above: compute the expected value without the action |
| `domain_graph` | no context edge grows past ops/baselines/domain_graph.tsv (`verification/FR-043`) | diff | `compile` | edit the edge printed above: call the context's export instead; a deliberate raise is `mix run --no-start ops/scripts/domain_graph.exs --write-baseline --allow-raise` with the reason in the commit |
| `effects.check` | no external call or after-commit enqueue from a resource change (`platform/FR-023`) | whole | `compile` | edit each file:line printed above: declare the call in the resource's `effects` section; drop each stale line from ops/baselines/effects_check.tsv |
| `lint.max_runs` | a `max_runs:` literal states its reason (`verification/FR-019`) | diff | `compile` | edit each file:line printed above: drop the literal or state its reason in a comment |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | diff | `compile` | run `mix usage_rules.sync --yes`; `mix fix` runs it |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` | run `mix openspec.ash.sync`; `mix fix` runs it |

`mix prepush`:

| Step | Checks | Scope | Needs | Fix |
|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  | edit the file and line the compiler printed above |
| `packages compile alone` | each kernel package compiles outside the umbrella (`agents/FR-440`, `platform/FR-004`) | whole |  | edit the package file and line the compiler printed above |
| `deps.unlock` | no unused entry in mix.lock | whole |  | run `mix deps.unlock --unused` |
| `format` | the formatter would change nothing | whole |  | run `mix format` |
| `frozen corpus` | nothing under docs/legacy/ changed | whole |  | run `git restore --source=HEAD --staged --worktree docs/legacy` |
| `assets.stale` | built bundles are newer than their sources | whole | `compile` | run `cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build` |
| `vendor_tailwind` | the vendored Tailwind build matches `config :tailwind` | whole | `compile` | run `cd apps/axonn && mix design.vendor_tailwind` |
| `design.lint` | design-system rules and the studio and kit ceilings | whole | `compile` | edit each file:line printed above; for a ceiling, shrink the file or raise its row in apps/axonn_web/studio-surface.ceiling with the reason in the commit |
| `lint.comments` | comments state what is true now, never history | whole | `compile` | edit each file:line printed above: delete the comment or say what is true now; history goes in the OpenSpec change |
| `lint.template_comments` | base-template comments speak about the application | whole | `compile` | edit each file:line printed above: rewrite as a one-line rule for the application, or delete it |
| `gettext` | the gettext catalogue holds every msgid (`studio/FR-189`) | whole | `compile` | run `cd apps/axonn_web && mix gettext.extract --merge` |
| `canvas_editor` | the editor engine's own node tests | whole |  | edit the failing test printed above, under packages/canvas-editor/ |
| `lint.examples` | a changed action has a companion or an untested reason (`verification/FR-009`) | whole | `compile` | edit the action printed above: add its `*_examples_test.exs` companion or an `untested` reason |
| `lint.tautology` | no ensures or expect runs the action it checks (`verification/FR-006`) | whole | `compile` | edit each file:line printed above: compute the expected value without the action |
| `domain_graph` | no context edge grows past ops/baselines/domain_graph.tsv (`verification/FR-043`) | whole | `compile` | edit the edge printed above: call the context's export instead; a deliberate raise is `mix run --no-start ops/scripts/domain_graph.exs --write-baseline --allow-raise` with the reason in the commit |
| `effects.check` | no external call or after-commit enqueue from a resource change (`platform/FR-023`) | whole | `compile` | edit each file:line printed above: declare the call in the resource's `effects` section; drop each stale line from ops/baselines/effects_check.tsv |
| `lint.max_runs` | a `max_runs:` literal states its reason (`verification/FR-019`) | whole | `compile` | edit each file:line printed above: drop the literal or state its reason in a comment |
| `usage_rules` | the generated skills match the usage rules they come from (`verification/FR-055`) | whole | `compile` | run `mix usage_rules.sync --yes` |
| `openspec.ash.sync` | derived spec zones match the resources | whole | `compile` | run `mix openspec.ash.sync` |
| `openspec.check` | every OpenSpec and docs process check | whole | `compile` | edit what the Fix: line under each failing check above names |
| `sandbox.prewarm_audit` | the generated apps' template lock against OSV | whole | `compile` | edit the advisory printed above: bump the template lock in range |
| `sobelow` | security findings at medium confidence or above | whole |  | edit the finding printed above; a reviewed false positive gets a row in apps/axonn/SOBELOW-SKIPS.md and its fingerprint in apps/axonn/.sobelow-skips |
| `test.affected` | the test files with no recorded pass, in lanes (`testing/FR-003`) | whole | every step above | edit the failing test in the lane log printed above |
| `test.contracts` | every open change's contract graders | whole | every step above | edit the failing test in the lane log printed above |
| `test.tiers` | the tiers no default run includes | whole | every step above | edit the failing test in the lane log printed above |

`mix openspec.check`:

| Check | Fix |
|---|---|
| change shape | edit each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/ |
| openspec validate | edit the change file and line `openspec validate --all` printed above |
| openspec.ids.check | edit the colliding id printed above in the open change; `mix openspec.id.next` gives a free one |
| openspec.status.check | edit each change printed above: its status in tasks.md must match its ticked tasks |
| openspec.evidence --check | edit each tasks.md line printed above: a Fault-injection and Caught-by pair, a mutate record, or `{no-behavior: reason}` |
| mutants.check | edit each record printed above: rerun its `mix mutate --record` or kill the surviving mutant |
| contract test location | edit each contract test printed above: move it to the path it names |
| docs.refs | edit each doc line printed above: point the reference at code that exists |
| docs.links | edit each doc line printed above: point the link at a file and anchor that exist |
| archived scenarios promoted | edit each archived contract test printed above: a `# promoted-to:` line naming its live test |
| tier table | edit the tier table rows printed above, in docs/agents/testing.md |
| debugging doc | edit docs/agents/debugging.md where it no longer matches the code printed above |
| gates.check | run `mix gates.check --write` |
| docs.rules | edit each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)` |
| ratchet raises explained | edit each raise printed above: a `Ratchet-Raise: <file> <path> -- <reason>` trailer on a branch commit |
| ratchet raise counts | edit the ceiling or baseline printed above: shrink it back before raising it again |
| bookkeeping.attributes | edit `.gitattributes`: give each file printed above the `merge=bookkeeping` attribute |
<!-- gates:end -->

- **`precommit` checks the product, on every commit.** Each step is cheap on
  a warm `_build`, and each guards a defect in the diff being written: by push
  time the commit that explains it is several commits back.
- **One run reports every failure, each with its fix.** A failed step does
  not stop the run: every step whose prerequisites passed still runs, a step
  whose prerequisite failed is reported as skipped naming it, and the run
  ends with the table of steps, results, seconds and fixes, then exits
  non-zero (`verification/FR-044`). A step's own message names the file and
  line to edit (`verification/FR-045`).
- **`mix fix` runs the mechanical fixes.** It runs `precommit`'s steps, then
  the `run` fix of each failed step (format, gettext extraction, asset
  builds, the derived-zone sync, unused lock entries), and prints the fixes
  that need a person. Raising a ceiling is never a mechanical fix.
  `--dry-run` prints the commands. (check: apps/axonn/test/mix_tasks/gates_test.exs)
- **The steps marked `diff` are scoped to the diff.** They run on the changed
  files, or are reported unaffected when no changed file can affect them
  (`Axonn.DiffScope`, fed by `Axonn.ChangedFiles`). When the diff cannot be
  read, a step runs whole. `prepush` runs every step over the whole tree.
- **Only a Claude Code session's commit runs `precommit`.** The `elixir`
  plugin's hook runs it; `.githooks/` has only `commit-msg` and `pre-push`. A
  commit made outside a session is first checked at the push to `main`.
- **Ratchets only fall without a written reason** (`verification/FR-041`
  to `FR-043`). `design.lint` holds a studio file under the header caps of
  `studio-surface.ceiling` with no row; a row is for a file over a cap, and
  `mix design.lint --write` lowers rows and deletes needless ones. The
  `domain_graph` precommit step, scoped to `lib/` diffs, fails an edge
  new or above `ops/baselines/domain_graph.tsv` and passes one that fell,
  naming `--write-baseline`. `commit-msg` refuses a staged ceiling or
  baseline row that rises without a `Ratchet-Raise: <path> <row> --
  <reason>` trailer or a `# change: <id>` annotation on the row.
  `openspec.check` repeats that check over the branch, for commits made
  with `--no-verify`, and holds the 30-day raise count per file under
  `ops/baselines/ratchet_raises.tsv`.
- **Ceilings and baselines merge by row key** (`verification/FR-050`,
  `FR-051`). `.gitattributes` gives every `*.ceiling` and
  `ops/baselines/*.tsv` the `bookkeeping` driver, which `mix setup`
  registers (`ops/scripts/bookkeeping_merge.exs`). A row one side changed
  takes that side; a ceiling row both sides changed takes the lower value
  of each field. A baseline row both sides changed is the only conflict
  left: its marker names the command that re-measures it, so run that
  rather than pick a side. `openspec.check` fails a tracked file the
  attributes miss and names the line to add.
- **Every step is a check, never a mutation.** `mix format` and `mix
  deps.unlock --unused` rewrite the tree and exit 0, so as gate steps they
  cannot fail. CI throws the working tree away, so with those forms it
  silently reformatted, pruned `mix.lock` and reported a pass. (check: apps/axonn/test/mix_tasks/openspec_check_wiring_test.exs)
- **`test` is not in `precommit`.** The `elixir` Claude Code plugin runs
  `precommit` on every `git commit`; with the suite in it, each commit waited
  about three minutes (measured), which pushes towards fewer, larger commits.
- **`mix openspec.check` checks the process, once per push.** OpenSpec shape
  and validity, requirement ids, `status:`, spec evidence, fault-injection
  records, contract-test location, `docs.refs`, `docs.links`, archived scenario
  promotion, the tier table in `testing.md`, `debugging.md` and the gate
  table above (`gates.check`). It reads
  `openspec/` once and reports every failing check together.
  It runs once per push: `.githooks/pre-push` runs it for a push to any other
  branch, and `prepush` runs it for a push to `main`. `verify` runs it too.
  Before this, nine of `precommit`'s eighteen steps graded the
  process and each commit paid for all of them.
- **No step runs twice on one path** (commit, non-trunk push, trunk push,
  loop). `openspec_check_wiring_test.exs` expands each path to its flat step
  list and fails on a repeat.
- **`prepush` adds the suites, and only a push to `main` runs it.** Until
  2026-09-09 every push ran the full suite, taxing feature branches that
  nobody was merging yet. Other pushes get `openspec.check` alone: the product
  half already ran on each commit.
- **Sobelow runs in `prepush`, not on commit** (operator, 2026-09-25). A
  commit-time scan held every commit on one pre-existing finding. It fails at
  medium confidence or above. A reviewed false positive is a row in
  `apps/axonn/SOBELOW-SKIPS.md` and a fingerprint in `.sobelow-skips`.
- **The suites run side by side, and the two app suites in partitions.**
  Each lane is its own `mix test`, so it gets its own Postgres container, and
  `config/test.exs` hashes its ports from `MIX_TEST_PARTITION`: a partition
  cannot reach another's sandboxes. On 2026-08-23 the partitions shared one
  cluster with the `:machine_global` sweep, which deleted their sandboxes (17
  failures); the container per invocation removed that. Measured 2026-10-14,
  four partitions of each app at once: `apps/axonn` 7499 tests in 414s
  against 1138s in one invocation, `apps/axonn_web` 3204 tests in 361s
  against 720s, the partitions' test counts summing to the unpartitioned
  totals. `AXONN_TEST_PARTITIONS` sets the count (default 4, `1` for none).
  Measured 2026-10-14 on 14 schedulers, every lane at once at ExUnit's
  default `max_cases` failed 13 tests on load alone in 22 min; at most
  `AXONN_TEST_LANES` lanes at once (default half the schedulers), each at
  half the schedulers' `max_cases` and the `:machine_global` lanes split
  half again as far and started first, failed 2 in 18 min.
  Each lane also gets its own `TMPDIR`: `ExSandbox.Mechanism.Docker` names
  its exec capture directory with a per-VM counter, so two lanes shared one
  and a migration failed with its output emptied.
  `mix test.lanes` runs every suite in these lanes. A gate that flakes under
  its own load gets `--no-verify`, so the load-sensitive graders carry `:soak`.
- **`prepush` runs the affected tests, not every suite** (`testing/FR-003`).
  Its suite step is `mix test.affected`: each lane runs only its app's test
  files whose closure key has no recorded pass, split across the lane's
  partitions. `mix test.lanes --full` is the whole tree; it records passes
  and fails on a closure miss (`testing/FR-004`), and is the run after a
  change to `ops/ports.exs` or `Ops.TestClosure`.
- **`prepush` runs every open change's contract graders** (operator,
  2026-10-16). `mix test.contracts` runs each `openspec/changes/*/contract`
  grader in a lane per app its `contract.yaml` names; `mix test.contracts
  <change>` runs one change's. Promotion at archive is unchanged.
- **`prepush` runs the tiers that ran only in CI** (operator, 2026-10-16:
  CI cannot start jobs). `mix test.tiers` runs `:integration_cli`,
  `:integration_reference` and `:stripe_live` each in its own lane with its
  switch set, `:integration_caddy` through `docker/run-routing-tests.sh`, and
  `:linux_bind_mount` on a Linux host; elsewhere it prints that the tier did
  not run.
- **`:machine_global` has its own `prepush` lanes.** The tier sweeps the whole
  Postgres cluster, but a lane is its own `mix test` invocation and so gets
  its own container, so the sweep cannot reach another lane's sandboxes.
  `prepush` runs its lanes side by side: `apps/axonn` with `--exclude
  machine_global:true` in partitions, `apps/axonn` with `--only
  machine_global:true` in partitions that set `AXONN_MACHINE_GLOBAL` to keep
  the tier, `apps/axonn_web` in partitions with `AXONN_REQUIRE_BROWSER`,
  `AXONN_A11Y` and `AXONN_SOAK` set, and every other app and package with a
  `test/test_helper.exs`, a package with `MIX_DEPS_PATH` at the umbrella's
  `deps/` (`base_lanes/0` and `partitioned/2` in `mix.exs`). A selected test
  file under no lane fails the step naming it. The tier was the
  gate's long pole. Measured 2026-10-14: its 392 tests took 2266s in one lane
  and 902s in four partitions, 108 + 122 + 81 + 81 tests, none failing.
  CI runs `--only machine_global:true` as its own shard too. Use the value
  form `machine_global:true`: a bare tag would also exclude a test marked
  `machine_global: false` and run it nowhere.
- **Each app runs its own `test` alias, in its own directory.** A task runs
  once per Mix project, and a root `mix test` runs both apps' aliases in the
  umbrella's context, so each alias reruns its task with `--suite-dir`, and
  `prepush` shells out once per lane, with a log per lane.
- **Every suite run gets its own Postgres.** `:real_schemas` truncates every
  public table and commits, so two runs sharing one database delete each
  other's rows.
- **`apps/axonn_web`'s `test` builds assets only when the run needs them.**
  The browser suite asserts on the bundle, not on compiled code: colocated
  hooks are extracted at compile time and bundled into `app.js`. So `mix
  axonn_web.test.assets` builds when a bundle is stale or the run selects a
  browser test. `mix setup` fetches the npm tree and Playwright's
  `chromium-headless-shell`; `mix test` never downloads. (check: apps/axonn_web/test/mix/assets_step_test.exs)
- **`pre-push` checks the workflow files first, on every push.** GitHub runs
  no job from a workflow file it refuses, and the run still lists as an
  ordinary red X: a gate that is off looks like one that fails.
  `test/repo_drift_test.sh` holds the detector.
- **`pre-push` unsets git's hook environment before any step.** Git exports
  `GIT_DIR`, `GIT_INDEX_FILE` and the rest into every hook. Inherited by `mix
  test`, they point the suites' temporary repositories at this repository and
  let a test write its index.
- **A push to `main` needs ssh keepalives.** Git reads the remote's refs and
  then holds the connection idle through `prepush`; without keepalives the push
  dies with exit 141 (SIGPIPE), prints no error and transfers nothing. Push
  with `GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o
  ServerAliveCountMax=200"`, then check that `git rev-list --count
  origin/main..HEAD` is 0.
- **The build lock is keyed on the path string.** The two apps share one
  `_build` safely. Worktrees that symlink one `_build` do not, so clone it
  with `cp -Rc`. (unenforced)
- **`verify` is the agent loop's gate 30.** It is `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check` and
  `openspec.check`. It does not compile, because gate 10 has just run
  `compile --warnings-as-errors`, and the loop runs the suites scoped as
  `verify.change` (gate 50). `mix mutate` is in no gate. There is no
  credo.
- **Each path's median, MEASURED 2026-09-26** before and after
  `keep-only-the-process-checks-that-catch-defects` (its `research.md`, 1.1
  and 7.3). The after run was taken at load average 16, so it is an upper
  bound.

  | path | before | after |
  | --- | --- | --- |
  | `precommit`, clean tree | 10.07s | 2.07s |
  | pre-push, other branch | 13.42s | 5.18s |
  | pre-push to `main`, before `prepush` | 6.49s | 5.38s |
  | loop 10, compile | 1.53s | 2.00s |
  | loop 20, derived write | 2.22s | 1.55s |
  | loop 30, `verify` | 5.77s | 8.19s (6.61s of it `openspec.check` under load) |
  | loop 50, `verify.change`, no app touched | 1.55s | 1.40s |
