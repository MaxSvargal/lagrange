## Context

For the motivation, see proposal.md under Why. This section covers only what
the approach depends on, as of 52c82093.

- **Retries.** `Gatehouse.Tests.Lanes.retry_failures/6`
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:381-424`) reruns up to
  10 failed tests alone. When a rerun passes, it prints
  `flaky, passed on retry` (line 414), returns 0, and keeps nothing.
- **Shared stores.** The store sits under `git rev-parse --git-common-dir`
  (`packages/gatehouse/lib/gatehouse/tests/store.ex:13-15`), so every
  worktree shares it. The catch ledger follows the same rule
  (`packages/gatehouse/lib/gatehouse/catches.ex:12-17`), and CI copies it out
  as an artifact (`ci/gate.gitlab-ci.yml`, `.lagrange_catches`).
- **Full-run split.** The `--full` path (`lanes.ex:136-138`) uses
  `side_by_side_lanes`, which hands ExUnit `--partitions` (`lanes.ex:749`).
  That splits files by hash, not by duration. The affected path already
  balances by recorded duration through `split/6` (`lanes.ex:702-710`), using
  `Affected.async_weighted/4` and `Affected.balanced/3`
  (`packages/gatehouse/lib/gatehouse/tests/affected.ex:283`, `:301`).
- **Job settles.**
  - `Lagrange.Platform.Test.settle/1`
    (`packages/lagrange_kernel/lib/lagrange/test_kit/test.ex:33-84`) drains
    the kernel, billing and storage queues with `Oban.drain_queue/1`.
  - `left/1` (lines 73-84) selects every available job, whoever enqueued it.
  - The engine kit's `drain/3` and `jobs_left/1`
    (`packages/lagrange_engine/lib/lagrange/test_kit/test.ex:550-564`, `:615`)
    work the same way.
  - Oban's drainer calls `conf.engine.fetch_jobs/3` in the caller's process
    (`deps/oban/lib/oban/queues/drainer.ex:70-71`, Oban 2.24.1).
  - In `:test`, FairEngine stamps `meta["axonn_owner"]` on every insert from
    a process with an owner
    (`packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex:150-162`),
    and `fetch_jobs/3` is defined at line 58.
  - FR-076 already promises "the jobs that the calling test's work left".
    The code does not keep that promise.
- **Owners.**
  - `Lagrange.Owner` (`packages/lagrange_resource/lib/lagrange/owner.ex`)
    delegates to `LagrangeTestKit.Owner` in `:test` and is plain `$callers`
    in any other environment.
  - `LagrangeTestKit.Owner.value/2`
    (`packages/lagrange_test_kit/lib/lagrange_test_kit/owner.ex:122`) already
    reads a key from the nearest process dictionary along the owner chain.
- **Named node tables.**
  - Pacing keeps `@table __MODULE__.Table`
    (`packages/lagrange_hosting/lib/lagrange/hosting/routing/pacing.ex:50`,
    created at `:195`). `reset/0` at `:109` empties it, and
    `packages/lagrange_hosting/surface.baseline:544` marks that function
    `test-only`.
  - The same pattern appears in `authorization_ledger.ex:66,157`,
    `refusal_collector.ex:73` and `credential_probe/secrets.ex:70`.
- **Hygiene rows.** `LagrangeGen.TestHygiene`
  (`packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex:22-131`) holds
  them, and `Gatehouse.SourceRules.TestHygiene` runs them (FR-053). An added
  hit is refused, and existing hits count against `test.ceiling`. The
  `polls` row's `@deadline` regex (line 19) already catches
  `System.monotonic_time(...) -`. Nothing catches `:timer.tc`.
- **Journey browser acts.**
  - The journey runner
    (`packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey/runner.ex`)
    waits for `[data-phx-main].phx-connected` after a visit (`:135`) and
    asserts `shows:` through `PhoenixTest.assert_has` (`:233-245`).
  - Nothing ties an expectation to the server having handled the act, so a
    selector already in the page passes at once. axonn 3044856ba is that
    case.
- **Shell sandbox stage.** `LagrangeWeb.Shell.Hooks`
  (`packages/lagrange_web_kit/lib/lagrange_web/shell/hooks.ex:22-26`) already
  compiles a `:sandbox` stage that is empty outside `:test`, gated on
  `config :lagrange_web_kit, :sql_sandbox`.
- **Browser pool.** phoenix_test_playwright 0.17.0 checks a browser out of
  `:default_pool` per module in `setup_all`. `new_session` opens a fresh
  BrowserContext per test (runner `:290-303`). Journey browser modules run
  `async: false` (`journey.ex:87`), so a lane already holds one browser and
  opens one context per test.
- **Lagrange contract lanes.** `ops/lib/lanes.ex:249-269` runs every
  non-draft grader on every gate. `due_tiers/0` (`:272-300`) skips already
  passed files through `Closure.unpassed_in/3`.
- **axonn.**
  - `written_here/0` and `own_run_ids/1` live in
    `apps/axonn_web/test/support/shared_helpers.ex:158-170`.
  - ccbd7f353 traced a count leak to concurrent `:committing` modules.
  - 258162786 made the frame TLS test serial because other async modules
    call `Pacing.reset/0`.

## Goals / Non-Goals

**Goals:**

- Each of the five classes is either impossible through a kit default, or
  refused on an added line by a check that already runs in `precommit`.
- A pass on retry becomes durable data that a gate acts on.

**Non-Goals:**

- New gate steps where an existing step can carry the check. The budget
  rides the `quarantine` step, the repeat run rides `package_repeat` and
  `product_repeat`, and the lint rows ride `source_rules`.
- A change to app code outside test builds, apart from the table seam's
  inlined no-op.

## Decisions

The groups are ordered by expected flake reduction per unit of work. The
order in tasks.md follows it.

### D1. Scope the drain in FairEngine's `:test` fetch (class 4)

FairEngine's `fetch_jobs/3` gains a `:test`-only clause. When
`Lagrange.Owner.lookup/0` returns an owner, the fetch adds this condition to
the query:

`meta->>'axonn_owner' = <owner text> OR (meta->>'axonn_owner' IS NULL AND <written_here>)`

`left/1` and `jobs_left/1` use the same condition. Because Oban's drainer
fetches in the caller's process, every `Oban.drain_queue` from a test is
scoped. That covers both kits' settles and any direct drain. It is one
clause in one module, and every settle caller benefits with no migration.

- Alternative: filter in each kit's `drain/1`. Rejected, because
  `Oban.drain_queue` has no job filter and the kits would have to
  reimplement the drainer.
- Alternative: give each test its own queue prefix. Rejected, because it
  costs a schema per test.
- A job inserted by a process with no owner, inside the test's transaction,
  still matches through `written_here`.

### D2. Promote `written_here/0` to `LagrangeTestKit.Queries` (class 2)

`LagrangeTestKit.Queries` (`packages/lagrange_test_kit/lib/lagrange_test_kit/queries.ex`)
already owns "the repo queries a piece of work issues". The new functions
are `written_here/0` and `own_count(repo, table, where \\ "true")`. They
move axonn's code as is.

The lint row is a `{:regex, ...}` row that matches `Repo.aggregate(`,
`Ash.count`/`Ash.count!` and `count(*)`, except lines that mention
`written_here`. The existing `except:` match form carries it.

A sandboxed count is exposed too: under Postgres read committed, rows that
a `:committing` module commits are visible to every sandbox transaction.

### D3. The flake ledger beside the catch ledger, and its budget in the `quarantine` step

- **Where the rows go.** `retry_failures/6` appends rows to
  `<git-common-dir>/gatehouse/flakes.tsv` through the path helper of
  `Gatehouse.Catches`. Each row holds time, test, file, lane, seed and short
  HEAD.
- **Why a separate file.** The catch ledger's columns are per step
  (`verification/FR-078`), so a flake row does not fit them.
- **Where the budget runs.** `Gatehouse.Tests.Quarantine` already reads tags
  and fails stale ones in the `quarantine` step
  (`mix gatehouse.quarantine --check`,
  `packages/gatehouse/lib/gatehouse/steps.ex:56-61`), which runs in both
  gates. It gains the budget read, and the step passes the task its gate so
  the task knows whether to fail or report.
  - "Since the file last changed" is
    `git log -1 --format=%ct -- <file>`, compared with each row's time.
  - The step fails in `prepush` and reports in `precommit`. Per the product
    rule, an unrelated local commit is never blocked by a test somebody else
    made flaky.
- **CI.** `ci/gate.gitlab-ci.yml` gains a `.lagrange_flakes` cache with key
  `gatehouse-flakes-$CI_PROJECT_ID` and `policy: pull-push`. Its
  `before_script` copies `gatehouse-flakes.tsv` into the common dir, and
  `after_script` copies it back out.
- Rejected alternatives:
  - A committed ledger, because every flake would be a merge conflict.
  - A database, which would add a service the gates do not have today.
- **Retention.** `Store.prune/2` prunes rows older than 14 days on read.

### D4. The ack hook in the shell's sandbox stage (class 3)

- **Server side.** `LagrangeWeb.Live.AckHook` joins the `:sandbox` stage
  under the same compile gate as `SandboxHook` (`hooks.ex:22-26`), so a
  production build has no hook. On mount, it attaches a `:handle_event`
  hook. That hook increments an assign and calls
  `push_event(socket, "lagrange:ack", %{n: n})`, which LiveView delivers in
  the reply to the event being handled.
- **Client side.** The runner installs one listener per visit with
  `PhoenixTest.Playwright.evaluate/2`, because 0.17.0 has no init-script API.
  The listener writes `document.documentElement.dataset.lagrangeAcks`.
  Before an act, the runner reads the value. After the act, it calls
  `assert_has("html[data-lagrange-acks='<n+1>']")`, which is the driver's
  own wait (`verification/FR-063`).
- **Public helper.** `Lagrange.TestKit.Ack.after_act/2` exposes the same
  logic for plain PhoenixTest tests.
- Rejected alternatives:
  - A MutationObserver on LiveView's `phx-*-loading` classes. Those are
    LiveView internals, and they change between versions.
  - Rendering the count in the layout, which would mean editing every app's
    layout.

### D5. The pre-act snapshot check in the journey runner (class 3)

Before each browser act, the runner evaluates each later `shows:` selector
with `document.querySelector`. One evaluate per act returns a list. A
selector that matched fails with the message in `verification/FR-907`. This
check runs at journey runtime because the initial render is only known
then. A static lint cannot know it.

### D6. A private table through `Lagrange.Owner.table/1` (class 1)

- **The seam.** `Lagrange.Owner.table(name)` returns `name` outside `:test`,
  and that function is inlined. In `:test` it delegates to
  `LagrangeTestKit.Owner.table/1`. That function finds the owner with
  `lookup/0`, reads `{:lagrange_table, name}` from the owner's dictionary
  through the existing `value/2` reader, and falls back to `name`.
- **Taking a copy.** `LagrangeTestKit.Owner.private_table!(name)` creates a
  table. It is public, owned by the test process, and made with
  `:ets.info(name)`'s `type`, `keypos`, `read_concurrency` and
  `write_concurrency`. It is registered under that key, and a `tables:` tag
  on DataCase calls it.
- **Library change.** Pacing and the other three hosting tables replace
  `@table` in their `:ets` calls with `table()`, which is
  `Lagrange.Owner.table(@table)`.
- Rejected alternative: `Registry` per test. That still needs a seam, and
  it costs more.
- **Reset row.** Its `match` gains a qualifier, `async_only: true`, which
  `Gatehouse.SourceRules.TestHygiene` evaluates with the `@sync_use` regex
  that `SuiteChecks` already holds (`suite_checks.ex:14`). ExUnit runs serial
  modules after the async ones, so a reset in a serial module cannot race an
  async test in the same VM.
- **Which `reset` calls match.** The `test-only` reset names are read from
  each package's `surface.baseline` at rule load. That avoids a second list.

### D7. Hygiene rows for unsupervised starts and timing (classes 4 and 5)

- Both are `{:call, mfas}` rows in `@rules`, and they need no engine change.
- The timing row's `instead` points at `LagrangeTestKit.Queries` counts or
  at moving the check to a quiet tier. A quiet tier is an existing tier tag
  that runs alone, such as `soak`.
- The `wall_clock` row stays limited to the clock trees.

### D8. Repeat until failure in the existing repeat steps

`SuiteChecks.seeded_runs/3` (`suite_checks.ex:251`) gains a sibling,
`repeat_runs/3`. It runs `mix test <files> --repeat-until-failure N` under one
lane slot. `Repeat.packages/4` (`repeat.ex:23`) and `Repeat.product/3`
(`:94`) call it after the seeded runs, on the same selection. The run reuses
`SuiteChecks.settle/3` (`:371`) to tell load from seed.

`N` is `GATEHOUSE_REPEAT_UNTIL_FAILURE`, which defaults to 10.

### D9. A full run through the affected split

When given `--full`, `lanes_main` builds its lanes with
`affected_lanes(table, root, Affected.full(root))` instead of
`side_by_side_lanes`, so both runs share one split. This removes code: the
`--partitions` path stays only for `named_lanes`.

### D10. Contract lanes through `Closure.unpassed_in`

`contract_lanes/1` filters its grader files with
`Closure.unpassed_in(graph, store, files)`, which is the call `due_tier/3`
makes. When graders were named explicitly (a non-empty `changes`), it runs
them all. When the graph has no entry for a grader, it keeps that grader.

### D11. One browser per lane is verified, not built

The pool already behaves as required (see Context). The task asserts it with
a two-test browser module and counts `Browser.newContext` against one
`launch` through Playwright's protocol log.

### Reuse record

| Candidate | Found at | Adopted? | Why |
|---|---|---|---|
| `Gatehouse.Catches.path/1` | `catches.ex:12` | Yes | The common-dir path and append-or-print behaviour for the flake ledger. |
| `Gatehouse.Tests.Store` | `store.ex:13-114` | Partly | The common-dir root and `prune/2`. Its key-file layout does not fit a row log. |
| `Gatehouse.Tests.Quarantine` / `quarantine` step | `quarantine.ex` | Yes | Carries the flake budget, so no new step is added. |
| `Repeat.packages/4`, `Repeat.product/3`, `SuiteChecks.settle/3` | `repeat.ex:23,94`, `suite_checks.ex:371` | Yes | Carry the repeat-until-failure run and its load-versus-seed report. |
| `Lanes.affected_lanes/3`, `Affected.balanced/3` | `lanes.ex:637`, `affected.ex:283` | Yes | The full run reuses the duration split. |
| `Closure.unpassed_in/3` | `ops/lib/lanes.ex:293` | Yes | The contract-lane skip. |
| `LagrangeGen.TestHygiene` rows and `source_rules` | `test_hygiene.ex:22` | Yes | Every new lint is a row. Only the reset row needs a qualifier. |
| `Lagrange.Owner` / `LagrangeTestKit.Owner.value/2` | `owner.ex:122` | Yes | The private-table lookup. |
| `LagrangeTestKit.Config.with_config/2` | `config.ex:19` | Yes | The fix the reset row names for `:persistent_term`. Per-test terms are not rebuilt. |
| FairEngine `carry_owner/1` | `fair_engine.ex:150` | Yes | Owner meta already exists, so the scoped fetch only reads it. |
| `LagrangeWeb.Shell.Hooks` `:sandbox` stage | `hooks.ex:22` | Yes | The test-only compile gate for the ack hook. |
| `PhoenixTest.Playwright.evaluate/2` and `assert_has` | deps 0.17.0 | Yes | The listener install and the event wait. |
| `Oban.Testing` `assert_enqueued`/`perform_job` | deps | No | It does not settle chained jobs (FR-076), which the kits exist for. |
| `ExUnit --repeat-until-failure` | Elixir 1.17+ | Yes | Already named in `docs/agents/testing-practices.md:22` (P13). |
| ExUnit `--partitions` | stdlib | Dropped for `--full` | Hash split, blind to duration. |
| `Lanes.ports/0` | `lanes.ex:426` | Kept as is | Already closes port collisions. |

### Enforcement per rule

| Rule | Mechanism |
|---|---|
| FR-910 private table | Kit default by tag. Its oracle is the Pacing async test pair. |
| FR-911 no node-wide reset in async | `source_rules` hygiene row with `async_only`. Existing hits count against `test.ceiling`. |
| FR-912 scoped count | Kit function. |
| FR-913 no unscoped count | `source_rules` hygiene row. |
| FR-914 settle scope | Code in FairEngine `:test` fetch, which no caller can bypass. |
| FR-915 supervised start | `source_rules` hygiene row. |
| FR-916 no timing budget | `source_rules` hygiene row. |
| FR-917 ledger | Lane runner code. |
| FR-918 budget | The `quarantine` step, which fails in `prepush` and reports in `precommit`. |
| FR-919 repeat until failure | `package_repeat` / `product_repeat` in `prepush`. |
| FR-920, FR-921 | Lane planning code. |
| verification/FR-906 ack | Journey runner code, plus the kit helper. |
| verification/FR-907 pre-act match | Journey runner code, at runtime. |

## Risks / Trade-offs

- **Scoped fetch hides needed jobs.** A test that relied on draining another
  test's jobs now sees them stay. → Such a test was already order-dependent.
  The settle failure names the queues, and `left/1` is scoped too, so a job
  the test truly owns is never hidden.
- **Ack misses some acts.** An act that triggers no LiveView event, such as
  a plain link or JS-only UI, never raises the count. → The runner waits
  only on acts that push an event (`click`, `fill` with `phx-change`,
  `submit`), and the ack helper refuses other acts with a message. `ack: false`
  opts out.
- **Ack listener lost on reload.** A full page navigation drops the
  listener. → The runner reinstalls it after each visit and after each
  connected wait.
- **Reset row exempts serial modules.** If a serial module's VM partition
  runs beside async modules of another partition, a reset can still race.
  → Partitions are separate VMs, so a node table is not shared across them.
- **CI cache eviction.** The cache can lose the flake history. → The budget
  then undercounts, so it fails open rather than blocking. The catch ledger
  artifact keeps 90 days for reports.
- **Repeat cost.** `--repeat-until-failure 10` adds time to every push. →
  The runs are bounded by the FR-079 selection (changed files only) and by
  the budget slots, and `GATEHOUSE_REPEAT_UNTIL_FAILURE=0` disables them.

## Migration Plan

1. Land the framework groups in task order. Each one is independent and
   ships behind no flag, since the lint rows refuse added lines only.
2. Raise the `test.ceiling` rows by the existing hits in each tree in the
   same commit that adds a row.
3. axonn adopts on its next Lagrange pin, in the follow-up group in
   tasks.md. Each migration lowers a ceiling.
4. To roll back, revert the commit. The ledger file is unused data.

## Open Questions

None that change the specs or tasks. These defaults were chosen without
asking:

- Flake budget: 2 retry-passes in 14 days, counted from the file's last
  change.
- `--repeat-until-failure` count: 10.
- The budget fails `prepush` only, and `precommit` reports.
- The ledger is a separate `flakes.tsv` beside `ledger.tsv`, carried through
  CI by the job cache, never committed.
- The ack is pushed by the server through a test-only hook, and the browser
  listener is installed with `evaluate/2`.
- Private tables are opt-in by `tables:` tag, not on by default for every
  test.
- The browser pool size is left at the library default and verified, not
  pinned.
