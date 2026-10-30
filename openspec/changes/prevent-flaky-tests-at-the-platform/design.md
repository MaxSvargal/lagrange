## Context

For the motivation, see proposal.md under Why. This section covers only what
the approach depends on, as of 52c82093.

- **Retries.**
  - `Gatehouse.Tests.Lanes.retry_failures/6`
    (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:381-424`) parses
    `file:line` locations and setup_all modules from the lane log, then
    reruns up to 10 of them in one `mix test`.
  - When the rerun exits 0, it prints `flaky, passed on retry` (line 414)
    and keeps nothing. A partial pass also keeps nothing.
- **Per-lane ports.** Free ports per lane come from the private
  `ports(table, env)` (`lanes.ex:426`).
- **Shared ledger path.** The catch ledger's path helper
  `Gatehouse.Catches.path/1` (`packages/gatehouse/lib/gatehouse/catches.ex:12-17`)
  is hard-wired to `ledger.tsv` under the git common dir, which every
  worktree shares. `Store.prune/2` (`store.ex:114`) deletes key files by
  mtime and has no row pruning.
- **Quarantine step.** `gatehouse.quarantine --check` runs in both gates
  (`packages/gatehouse/lib/gatehouse/steps.ex:56-61`,
  `ops/lib/gates.ex:301-306`). Neither caller passes the gate's name.
- **Oban drains.**
  - The drainer sets `:oban_draining` for the duration of a drain
    (`deps/oban/lib/oban/queues/drainer.ex:12,25`, Oban 2.24.1) and fetches
    through `conf.engine.fetch_jobs/3` in the caller's process (`:70-71`).
  - With `with_scheduled`, it first runs `update_all` over every scheduled
    and retryable job in the queue (`stage_scheduled`, `:27-40`).
- **FairEngine fetch.**
  - `fetch_jobs/3` (`packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex:58-100`)
    picks tenants in a recursive `keys` CTE, then the jobs in a locking
    `LATERAL`, each bounded by `demand`.
  - In `:test`, inserts stamp `meta["axonn_owner"]`
    (`carry_owner/1`, `:150-162`).
  - `LagrangeTestKit.Owner.handle_event` reads the same key back.
- **Kit settles.**
  - `Lagrange.Platform.Test.settle/2`
    (`packages/lagrange_kernel/lib/lagrange/test_kit/test.ex:55-64`) returns
    `:ok` on the first pass that runs nothing.
  - Its `left/1` (`:73-84`) selects every available job on its queues.
  - The engine kit's `drain/3` (`packages/lagrange_engine/lib/lagrange/test_kit/test.ex:550-564`)
    passes `with_scheduled`. Its `jobs_left/1` (`:615`) is already scoped by
    run id.
- **Tests that call the fetch directly.**
  - `fair_engine_locking_test.exs` inserts owner-less rows (`:63`) and
    fetches from `Task.async` (`:78`, `:97`, `:163`).
  - `fair_engine_test.exs` and axonn's `fair_fetch_test.exs` call
    `Oban.Engine.fetch_jobs` from the test process.
- **Owners.**
  - `Lagrange.Owner` (`packages/lagrange_resource/lib/lagrange/owner.ex`)
    delegates to `LagrangeTestKit.Owner` in `:test`.
  - `LagrangeTestKit.Owner.lookup/0` searches the caller chain and registers
    the caller under the owner it finds.
  - `value/2` (`owner.ex:122`) reads a key along `chain/0`.
- **Pacing.**
  - `@table __MODULE__.Table` is created at `pacing.ex:194`.
  - `reset/0` is at `:109` and is marked `test-only` at
    `surface.baseline:544`.
  - The GenServer writes the table from `handle_cast({:confirm, ...})`, a
    `Task.start` it spawns (`:216-222`), `handle_info({:issued, ...})`
    (`:229`) and its sweep timer.
  - `ready?` calls `:ets.whereis(@table)`.
  - `AuthorizationLedger.reset/0` is listed as `dead`, not `test-only`
    (`surface.baseline:57`).
- **Hygiene rows.**
  - The rows live in `LagrangeGen.TestHygiene`
    (`packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex:22-131`).
  - Its `findings/2` serves `source_rules` and `mix lagrange_gen.check_tests`.
  - `{:call, mfas}` resolves an alias with `Module.concat`
    (`:290-299`), so `Pacing.reset()` written through an alias never equals
    the full module.
  - The `{:host, []}` row is exempted by tag (`:355-401`).
  - Ceilings are `hygiene_<row>` (`:175-176`).
  - `Ops.KitSurface` (`ops/lib/kit_surface.ex:229-275`) requires every
    row's `instead:` to name a kit surface entry.
- **Journey runner.**
  - In `packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey/runner.ex`,
    `visit :run` waits for `[data-phx-main].phx-connected` (`:135`).
  - A path visit (`:154-160`) does not wait.
  - `:act` contexts get a fresh session per attempt (`:318-329`).
  - `shows:` uses `PhoenixTest.assert_has` (`:233-245`), which matches
    `visible=true` (phoenix_test_playwright 0.17.0, `playwright.ex:758`).
- **LiveView telemetry.** LiveView 1.2.12 emits
  `[:phoenix, :live_view | :live_component, :handle_event, :stop]`
  (`channel.ex:569`, `:858`). Hooks are unavailable to stateful components.
  Phoenix's JS `Socket.onMessage/1` and `LiveSocket.getSocket/0` are public.
- **Repeat steps.**
  - `Repeat.packages/4` (`repeat.ex:23-55`) runs whole suites of changed
    packages under seeds.
  - `Repeat.product/3` (`:94`) selects changed files and skips files
    recorded steady (`:103-113`).
- **Browser pool.** phoenix_test_playwright 0.17.0 checks a pool browser
  out per module in `setup_all`. `new_session` opens a fresh BrowserContext
  per test.
- **CI.** `.lagrange_gate` extends `.lagrange_toolchain` and
  `.lagrange_catches` (`ci/gate.gitlab-ci.yml:9-38`), with `GIT_DEPTH: 50`.
- **axonn.**
  - `written_here/0` lives at
    `apps/axonn_web/test/support/shared_helpers.ex:158-170`.
  - ccbd7f353 traced a count leak to `:committing` modules.
  - 258162786 made the frame TLS test serial because other async modules
    call `Pacing.reset/0`.
  - 3044856ba waited on a selector that was already in the page.

## Goals / Non-Goals

**Goals:**

- Each class is either impossible through a kit default, or refused on an
  added line by a row that `LagrangeGen.TestHygiene` serves to every
  reader.
- Production SQL stays the code under test.
- A pass on retry becomes durable data that a gate acts on, without blocking
  a push that did not cause the flake.

**Non-Goals:**

- New gate steps. The budget rides the `quarantine` step, the repeat rides
  `package_repeat` and `product_repeat`, and the rows ride `source_rules`.
- Lane rebalancing and the contract-grader skip. See the proposal's
  Non-Goals.

## Decisions

The groups are ordered by expected flake reduction per unit of work. The
order in tasks.md follows it, with `written_here` first because D1 uses it.

### D1. Scope fetches during a drain, inside the CTE and the LATERAL (class 4)

- **Where the filter applies.** `fetch_jobs/3` adds the owner condition only
  when `Process.get(:oban_draining)` is true and `Lagrange.Owner.lookup/0`
  returns an owner. The kits' `left/1` uses the same condition. Producers,
  direct fetches and the locking test keep the production query.
- **The condition.**

  ```
  meta->>'lagrange_owner' = <owner> OR (meta->>'lagrange_owner' IS NULL AND <written_here>)
  ```

  It goes into both the `keys` CTE probes and the `LATERAL`. If it sat only
  on the outer select, foreign rows would fill a tenant's `demand` and
  starve the test's own jobs.
- **Rejected alternative:** gating on `Mix.env() == :test`. That would swap
  in different SQL under every test, and the locking test would fail on its
  owner-less rows.
- **Scheduled jobs.** The kits stop passing `with_scheduled`. They first
  run a scoped `update_all` that makes available only their own
  scheduled or retryable jobs at or before the test clock, then drain. That
  closes the drainer's queue-wide `stage_scheduled`.
- **Unowned jobs.** `settle/2` checks the scoped `left/1` and also selects
  committed jobs that carry no owner. Those fail the settle as
  "unattributed", naming the queue and worker, with the hint
  `Lagrange.Owner.carry/0`. An owner-less committed job means an enqueue
  site dropped the owner, which is a defect to fix where the job is
  enqueued.
- **The rename.** `axonn_owner` becomes `lagrange_owner` in `carry_owner/1`
  and `LagrangeTestKit.Owner.handle_event`. Readers were found with
  `git grep axonn_owner` across Lagrange and axonn. Jobs persist only in
  test databases, so nothing in production needs a data migration. axonn's
  adoption task greps its tree for the old key.

### D2. Promote `written_here/0` to `LagrangeTestKit.Queries` (class 2)

- `written_here/0` and `own_count(repo, table, where \\ "true")` move
  axonn's code as is. The moduledoc gains one sentence.
- The count row is a `{:regex, sources, except: [..]}` row:
  - It matches `Repo.aggregate(Alias,`, `Ash.count!?(Alias` (the alias as
    the first argument) and `count(*)` without `where`.
  - Its `except:` becomes a list, so `tenant:`, `scope:`, `actor:` or
    `written_here` anywhere in the call's span exempts it. The span is the
    call's full AST range, so a multi-line call counts as one.
- Under read committed, rows that a `:committing` module commits are
  visible to every sandbox, so a bare count is exposed even in a sandboxed
  test.

### D3. The flake ledger, keyed by test and blob, and its budget in `quarantine`

- **Paths.** `Catches.path/2` takes the file name, defaulting to
  `ledger.tsv`, and the flake ledger uses `flakes.tsv`.
- **Rows.** `retry_failures/6` runs the retry with
  `--formatter ExUnit.CLIFormatter` as today, then compares the retried set
  with the retry log's failures. It writes one row per test that passed:
  - time
  - module and test name, from the lane log's `N) test <name> (<Module>)`
    line
  - file
  - `git rev-parse HEAD:<file>`
  - lane
  - seed, from the lane log's `Randomized with seed N`
  - branch
  - short HEAD

  A setup_all failure has no test name, so it writes a row with name `*`.
- **Budget.** `Gatehouse.Tests.Quarantine` gains the budget read:
  - It rewrites the file without rows older than 14 days.
  - It counts rows whose blob equals the file's blob in the current tree.
    That needs no history, so it works in shallow CI clones.
  - Gates pass `--gate precommit|prepush` to `gatehouse.quarantine --check`
    in `steps.ex:56-61` and `ops/lib/gates.ex:301-306`.
- **When prepush fails.** It fails on an over-budget test only when the test
  file, or a file in its closure, is in the push's diff, or when a row's
  branch is the pushing branch. The closure comes from `Affected.graph/2`,
  which `test.affected` already builds. Otherwise the step reports. A
  shared ledger therefore never blocks a person on a flake their change did
  not touch.
- **CI.** `.lagrange_flakes` declares `cache:` as a list holding the
  toolchain's entry and `{key: gatehouse-flakes, paths:
  [gatehouse-flakes.tsv], policy: pull-push, when: always}`.
  - `before_script` is `!reference [.lagrange_toolchain, before_script]`
    plus a best-effort copy into the common dir.
  - `after_script` copies the ledger out with `|| true`.
  - Cache eviction or a racing writer loses rows, so the budget fails open.
- **Rejected alternatives:**
  - a committed ledger, because every flake would be a merge conflict
  - a `%ct` cutoff, which is wrong on shallow clones
  - file-and-line keys, which drift with edits

### D4. The ack: a server telemetry message plus a page reply count (class 3)

- **Server half.** `Lagrange.TestKit.Ack` attaches a telemetry handler at
  kit start, only in `:test`, to
  `[:phoenix, :live_view, :handle_event, :stop]` and
  `[:phoenix, :live_component, :handle_event, :stop]`.
  - The handler runs in the LiveView process. It sends
    `{:lagrange_ack, event, redirected?}` to `Lagrange.Owner.lookup/0`'s
    owner, which the LiveView has through the sandbox hook.
  - This covers component events, which hooks cannot.
  - `redirected?` is read from the stop metadata's socket.
- **Page half.** A listener installed lazily with
  `PhoenixTest.Playwright.evaluate/2`, guarded by `window.__lagrangeAcks`,
  increments a counter on every `phx_reply` through
  `liveSocket.getSocket().onMessage`, and mirrors it to
  `document.documentElement.dataset.lagrangeAcks`.
- **Per interaction.**
  1. The runner evaluates the target's bindings (`closest('[phx-click]')`,
     its form's `phx-change`/`phx-submit`) and the current count in one
     call.
  2. It interacts.
  3. If there was a binding, it does `assert_receive {:lagrange_ack, ...}`
     with the smoke step bound. If the event did not redirect, it then does
     `assert_has("html:not([data-lagrange-acks='<before>'])")`. If it did
     redirect, it waits for the next page's connected selector.

  Taking a before-count per interaction (not per act), and waiting for
  "changed" rather than "exactly n+1", tolerates several events and several
  LiveViews.
- **Visits.** A path visit and `:act` session setup add the connected wait
  that `visit :run` has.
- **Public helper.** `Lagrange.TestKit.Ack.after_act(session, fun)` is the
  same routine for plain PhoenixTest tests.
- **Debounced pushes.** A JS-hook `pushEvent` (axonn's debounced editor) is
  not a binding. The helper's `expect: :event` option forces the wait for
  that case.
- **Rejected alternatives:**
  - an `on_mount` hook, which misses components and nested `live_render`
  - a MutationObserver on `phx-*-loading`, which reads LiveView internals
  - rendering the count in the layout, which would mean editing every app

### D5. Visible pre-act check, limited to the next act (class 3)

- Before an act, the runner collects the `shows:` selectors up to the next
  act. It checks each with the same `visible=true` locator that
  `assert_has` uses: one `PhoenixTest.Playwright` locator count per
  selector, at timeout 0.
- A selector that is visible fails, as `verification/FR-907` describes.
- `stays:` is the escape hatch. It asserts visibility after the act and
  skips the pre-check.

### D6. Private tables through `Lagrange.Owner.table/1` (class 1)

- **The seam.** `Lagrange.Owner.table(name)` returns `name` outside
  `:test`. In `:test` it delegates to `LagrangeTestKit.Owner.table/1`:
  1. It reads a per-process memo `{:lagrange_table, name}`, stored with the
     `$callers` head it was resolved for.
  2. On a miss, it calls a new side-effect-free `peek/0`. That is
     `lookup/0`'s search without registration.
  3. It reads the owner's `{:lagrange_table, name}` entry, memoises the
     result and returns it.

  The memo is checked against the current `$callers` head, so a pooled
  process that later runs as another test re-resolves.
- **Taking a copy.** The `private_tables:` DataCase tag (beside
  `keep_tables:`) calls `private_table!/1`. That creates a public table,
  owned by the test process, with `:ets.info(name)`'s options.
- **Pacing.** Request-path reads and writes use `table()`.
  - `handle_cast({:confirm, ...})` carries `Lagrange.Owner.carry/0` from the
    caller, and the spawned task `adopt/2`s it before writing.
  - `handle_info({:issued, ...})` and the sweep run as no test and use the
    named table.
  - `ready?` keeps `:ets.whereis(@table)`, because it asks whether the
    server is up, not about rows.
- **AuthorizationLedger** gets the same seam. The refusal collector and the
  secrets table have no async resetter today, so they stay as they are.
- **The handshake test.** It reaches Pacing through Caddy as no test, so it
  stays on the named table. It becomes safe to run async once the other
  modules stop resetting that table. Task 10.2 verifies it through that
  path.
- **Reset row.** It is a `{:regex, ...}` row with a new
  `async_only: true` qualifier, evaluated in `LagrangeGen.TestHygiene`. The
  qualifier matches only modules whose `use` line says `async: true`. The
  regex lists `\b(?:Pacing|AuthorizationLedger)\.reset\(`,
  `:ets\.delete_all_objects\(`, `:persistent_term\.(?:put|erase)\(`,
  `Req\.Test\.set_req_test_to_shared\b` and `Mox\.set_mox_global\b` in the
  row itself. Adding a library reset means adding a name.

### D7. Start and timing rows (classes 4 and 5)

- **Start row.** A new `{:call, mfas, with_arg: {:name, :_}, in: [:test,
  :setup]}` form, evaluated over the test, `setup` and `setup_all` bodies'
  AST ranges. A second `{:call, ...}` row matches unlinked `start`.
  `test_helper.exs` is not in `:tests` trees for this row.
- **Timing row.** It matches only `{:call, [{:timer, :tc}]}`. The `:perf`
  tag reuses the `{:host, []}` tag exemption (`test_hygiene.ex:355-401`).
- **The `:perf` tier.** It joins `LagrangeTestKit.Tiers.Generic` (tiers.exs)
  as a held tier that `Ops.TierLanes` runs with `--max-cases 1`.
- **Plumbing in each row's task.** Each row's `instead:` names a kit
  surface entry (`Ops.KitSurface`), its `anchor:` gets a row in
  `docs/agents/testing-practices.md`, and `mix fix` seeds its
  `hygiene_<row>` ceiling.

### D8. Repeat until failure in the existing repeat steps

- **Which files.** `Repeat.packages/4` filters the changed paths through
  `Repeat.selection/4` to changed `*_test.exs` files per package, and drops
  steady ones the same way `product/3` does.
- **The run.** A new `SuiteChecks.repeat_runs/3` runs
  `mix test <files> --repeat-until-failure N` under one lane slot. On a
  failure it reads the iteration's seed from the log and reruns the file in
  a fresh VM with `--seed`:
  - If the fresh run fails, the step blocks.
  - If it passes, the failure happened only on repetition in one VM, and
    the step reports it.
- **Cost bound.** Per push, the extra cost is the sum of the selected
  files' median durations from `Store.test_durations/1`, times N, plus one
  fresh rerun per failure. The step prints that bound before it starts.
  `N` is `GATEHOUSE_REPEAT_UNTIL_FAILURE` (default 10, 0 to disable).

### D9. One browser per lane is verified, not built

A two-test journey module under Playwright's protocol log must show one
browser launch and two `newContext` calls.

### Reuse record

| Candidate | Found at | Adopted? | Why |
|---|---|---|---|
| `Gatehouse.Catches.path/1` | `catches.ex:12` | Yes, widened to `path/2` | The common-dir path for the flake ledger. |
| `Gatehouse.Tests.Store.prune/2` | `store.ex:114` | No | It prunes key files by mtime, not rows. The ledger rewrites itself on read. |
| `Gatehouse.Tests.Quarantine` / `quarantine` step | `quarantine.ex`, `steps.ex:56` | Yes | Carries the budget, so no new step is added. |
| `Affected.graph/2`, `Closure` | `affected.ex`, `closure.ex` | Yes | The closure test for blocking a push. |
| `Repeat.selection/4`, steady store, `SuiteChecks.settle/3` | `repeat.ex:74,103`, `suite_checks.ex:371` | Yes | File selection and the load-versus-seed report for the repeat. |
| `ExUnit --repeat-until-failure` | Elixir 1.17+ | Yes | Already named in `docs/agents/testing-practices.md:21` (P13). |
| `LagrangeGen.TestHygiene` rows, `except:`, tag exemption | `test_hygiene.ex:22,355` | Yes | All four rows go here. The new forms are `async_only`, an `except:` list and a body-scoped call. |
| `Lagrange.Owner` / `LagrangeTestKit.Owner.value/2`, `carry/0`, `adopt/2` | `owner.ex:122` | Yes | Table lookup and Pacing's task. A side-effect-free `peek/0` is added. |
| `LagrangeTestKit.Config.with_config/2` | `config.ex:19` | Yes | The fix the reset row names for `:persistent_term`. |
| FairEngine `carry_owner/1` and Oban's `:oban_draining` flag | `fair_engine.ex:150`, `drainer.ex:12` | Yes | Owner meta and the drain gate already exist. |
| LiveView `handle_event` telemetry | `channel.ex:569,858` | Yes | Covers components, unlike `on_mount`. |
| `LagrangeWeb.Shell.Hooks` `:sandbox` stage | `hooks.ex:22` | No | An `on_mount` hook misses components. |
| `PhoenixTest.Playwright.evaluate/2`, `assert_has` | deps 0.17.0 | Yes | Listener install and the page wait. |
| `Oban.Testing` `perform_job` | deps | No | It does not settle chained jobs (FR-076). |
| `Lanes.affected_lanes/3`, `Affected.balanced/3` | `lanes.ex:637`, `affected.ex:283` | Kept | The gates already balance by duration, so nothing is added. |

### Enforcement per rule

| Rule | Mechanism |
|---|---|
| FR-910 private table | Kit tag. The oracle is the Pacing async pair. |
| FR-911 reset row | `source_rules` / `check_tests` row with `async_only`, counted against `hygiene_node_reset`. |
| FR-912 scoped count | Kit function. |
| FR-913 count row | `source_rules` row, counted against `hygiene_unscoped_count`. |
| FR-914 start row | `source_rules` row, counted against `hygiene_unsupervised_start`. |
| FR-915 ledger | Lane runner code. |
| FR-916 budget | The `quarantine` step. Prepush fails only on a touched test. |
| FR-917 repeat | `package_repeat` / `product_repeat`. |
| FR-076 (modified) | FairEngine drain-time clause and the kits' scoped staging. |
| FR-048 (modified) | `source_rules` row with the `:perf` tag exemption, plus the `:perf` tier. |
| verification/FR-906 | Journey runner, plus the public helper. |
| verification/FR-907 | Journey runner, at runtime. |

## Risks / Trade-offs

- **Hidden jobs.** A test that relied on draining another test's jobs now
  sees them stay. → Such a test was already order-dependent, and the
  unattributed-job failure names any owner-less leftover.
- **`written_here` timing.** The predicate is "txid in progress", so a
  `:committing` test cannot claim an owner-less job that a process inserted
  after the commit. → Such a job fails the settle as unattributed, pointing
  at `carry/0`.
- **Ack mismatch.** The telemetry message arrives, but the page reply never
  comes, for example on a dropped socket. → The page wait has the smoke step
  bound and fails naming the event. `ack: false` opts out.
- **Bindings set by JS.** A binding added by a JS hook at runtime is not seen
  before the act. → `expect: :event` forces the wait.
- **Memo staleness.** A memoised table can go stale in a pooled process. →
  The memo is keyed on the `$callers` head, and a miss re-resolves.
- **Lost ledger rows in CI.** Concurrent pipelines race on the cache. → The
  last writer wins, rows are lost, and the budget fails open.
- **Repeat time.** The extra time is printed before the run and is bounded
  by the changed files only. `GATEHOUSE_REPEAT_UNTIL_FAILURE=0` disables it.

## Migration Plan

1. Land the framework groups in task order. Each row seeds its
   `hygiene_<row>` ceiling with the existing hits in the same commit.
2. In the commit that changes the meta key, check that
   `git grep axonn_owner` returns nothing in Lagrange.
3. axonn adopts on its next pin, in the follow-up group. Each migration
   lowers a ceiling.
4. To roll back, revert the commit. The ledger file is unused data.

## Open Questions

None that change the specs or tasks. These defaults were chosen without
asking:

- Flake budget: 2 retry-passes in 14 days on the test file's current blob.
- The budget blocks prepush only for a touched test or rows from this
  branch, and reports otherwise.
- An unattributed owner-less committed job fails the settle.
- `--repeat-until-failure` count: 10.
- Private tables are opt-in by tag, and only Pacing and AuthorizationLedger
  get the seam now.
- `:perf` is a new held tier with one case at a time.
- Browser pool size is left at the library default.
