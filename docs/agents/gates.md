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

`mix.exs` names the steps; this is why they sit where they do
(`check-the-product-at-commit-and-the-process-at-push`).

- **`precommit` checks the product, on every commit.** Compile with warnings as
  errors, unused lock entries, formatting, the frozen `docs/legacy/` corpus,
  stale built assets, the vendored Tailwind build, `design.lint`, the history
  lint `lint.comments`, gettext extraction and `openspec.ash.sync --check`.
  Each is cheap on a warm `_build`, and each guards a defect in the diff being written: by push time the commit
  that explains it is several commits back.
- **Six `precommit` steps are scoped to the diff.** `format`, `assets.stale`,
  `vendor_tailwind`, `design.lint`, `lint.comments` and `gettext` run on the
  changed files, or skip when no changed file can affect them
  (`Axonn.DiffScope`, fed by `Axonn.ChangedFiles`). When the diff cannot be
  read, a step runs whole. `prepush` runs all six over the whole tree.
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
  silently reformatted, pruned `mix.lock` and reported a pass.
- **`test` is not in `precommit`.** The `elixir` Claude Code plugin runs
  `precommit` on every `git commit`; with the suite in it, each commit waited
  about three minutes (measured), which pushes towards fewer, larger commits.
- **`mix openspec.check` checks the process, once per push.** OpenSpec shape
  and validity, requirement ids, `status:`, spec evidence, fault-injection
  records, contract-test location, `docs.refs`, `docs.links`, archived scenario
  promotion, the tier table in `testing.md` and `debugging.md`. It reads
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
  `chromium-headless-shell`; `mix test` never downloads.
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
  with `cp -Rc`.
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
