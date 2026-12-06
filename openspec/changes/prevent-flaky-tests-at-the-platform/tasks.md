## 0. Base (framework)

- [x] 0.1 Rebase `lane/flake-platform` onto `lane/kit-retry-fixes` (03e9fd86, a0daef1b, and the kit's `committing_jobs` cleanup once it lands there). Verify: `git merge-base --is-ancestor a0daef1b HEAD`. {no-behavior: takes in fixes that task 3 and task 7 build on}
  Result: `git merge-base --is-ancestor a0daef1b HEAD` exits 0 on 350d4f77f; 03e9fd86 is in the tree too, and `LagrangeTestKit.Database.committing_jobs/1` is wired in `data_case.ex:98`.

## 1. Own-row queries (framework, class 2)

- [x] 1.1 Add `LagrangeTestKit.Queries.written_here/0` and `own_count/3`, moved from axonn's `shared_helpers.ex:158-170`. Verify: `testing/FR-912/S1`. The oracle is a committed row from a `:committing` module, left out of the count.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/queries.ex -- flipped `=` to `<>` in the `written_here/0` predicate
  Caught-by: packages/lagrange_test_kit/test/examples/own_count_test.exs -- "testing/FR-912/S1: a committed row from another test is not counted"
- [x] 1.2 Add the `unscoped_count` row to `LagrangeGen.TestHygiene` (design D2):
  - Widen `except:` to a list.
  - Add the row's `docs/agents/testing-practices.md` anchor row.
  - Point its `instead:` at a kit `@surface` entry for `own_count/3`.
  - Seed `hygiene_unscoped_count` with the existing hits through `mix fix`.

  Verify: `testing/FR-913/S1` and `testing/FR-913/S2` in the hygiene rule test, plus `mix gates.check` for the anchor and surface checks.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- removed `written_here` from the scoped-count exception regexes
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_unscoped_count_test.exs -- "a count scoped by tenant, scope, actor or written_here is not a hit"

## 2. Drains run only the caller's jobs (framework, class 4)

- [x] 2.1 Make FairEngine's `fetch_jobs/3` add the owner clause (design D1) to the `keys` CTE probes and to the `LATERAL`, but only while `Process.get(:oban_draining)` is set and an owner resolves. Rename the meta key to `lagrange_owner` in `carry_owner/1` and in `LagrangeTestKit.Owner.handle_event`. Verify:
  - `testing/FR-076/S4` and `testing/FR-076/S6`;
  - `fair_engine_locking_test.exs`, `fair_engine_test.exs` and axonn's `fair_fetch_test.exs` pass unchanged;
  - `git grep axonn_owner` is empty in Lagrange.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex -- dropped the owner clause from the `LATERAL`
  Caught-by: packages/lagrange_kernel/test/lagrange/test_kit/settle_scope_test.exs -- "a FairEngine drain testing/FR-076/S4: another test's committed job is neither run nor counted"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex -- applied the owner clause without the `:oban_draining` check
  Caught-by: packages/lagrange_kernel/test/lagrange/test_kit/settle_scope_test.exs -- "a FairEngine drain testing/FR-076/S6: a fetch outside a drain is the production query"
  Result: the `lagrange_owner` rename landed earlier (`platform/FR-274`); `git grep axonn_owner` leaves only the read window of that change, dated 2026-12-31.
- [x] 2.2 Change `Lagrange.Platform.Test.settle/2` and `Lagrange.Engine.Test.drain/3`:
  - Stage only their own scheduled and retryable jobs, with a scoped `update_all`.
  - Drain without `with_scheduled`.
  - Make `left/1` use the D1 condition.
  - Report each owner-less committed job once as `unattributed job: <queue> <worker> <id>`, and still return `:ok`.

  Verify: `testing/FR-076/S1`, `S2`, `S3`, `S5` and `S7`.
  Fault-injection: packages/lagrange_kernel/test_kit/lagrange/test_kit/test.ex -- dropped the owner clause from `left/1`
  Caught-by: packages/lagrange_kernel/test/lagrange/test_kit/settle_scope_test.exs -- "testing/FR-076/S4: another test's committed job is neither run nor counted"
  Fault-injection: packages/lagrange_kernel/test_kit/lagrange/test_kit/test.ex -- removed the unattributed line print
  Caught-by: packages/lagrange_kernel/test/lagrange/test_kit/settle_scope_test.exs -- "testing/FR-076/S7: an owner-less committed job is reported, not failed"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/queries.ex -- dropped the owner clause from `stage_own_jobs/3`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/settle_scope_test.exs -- "testing/FR-076/S5: another test's scheduled job is not staged"

## 3. Flake ledger and budget (framework)

- [x] 3.1 Change `Gatehouse.Catches.path/1` to `path/2` (file name, default `ledger.tsv`). `retry_failures/6` appends one `flakes.tsv` row per test that passed on retry, including the passing part of a partial retry. The row's fields are listed in design D3, including the run's count of retry passes. The runner also writes one `unattributed` row per worker named by the settle's lines. A failed write is printed. Verify: `testing/FR-915/S1` to `S4`, with a stub `mix` whose first run fails two tests and whose retry fails one, and a log that holds an `unattributed job:` line.
  Result: rows hold the file as a path from the checkout root, so the budget (3.2) matches it against the push's diff.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- recorded retry passes only when no retried test failed again
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_ledger_test.exs -- "testing/FR-915/S2 a partial retry records the tests that passed"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- dropped the call that records unattributed workers
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_ledger_test.exs -- "testing/FR-915/S4 an unattributed job is recorded against its worker"
- [x] 3.2 `mix gatehouse.quarantine --check --gate <name>` reads the ledger:
  - It rewrites the file without rows older than 14 days.
  - It counts rows for the current blob, leaving out runs with three or more retry passes, which it reports as bursts.
  - It applies the same budget to workers with `unattributed` rows.
  - Prepush fails only on a touched test (closure through `Affected.graph/2`) or on rows from this branch. Otherwise it reports.
  - `GATEHOUSE_FLAKE_BUDGET=off` turns failures into reports.

  Pass `--gate` from `packages/gatehouse/lib/gatehouse/steps.ex:56-61` and Lagrange `ops/lib/gates.ex:301-306`. Verify: `testing/FR-916/S1` to `S6` against a fixture repo and ledger.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake_budget.ex -- failed every over-budget entry in prepush without the touched check
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_budget_test.exs -- "testing/FR-916/S2 an unrelated push only reports"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake_budget.ex -- counted a burst run's passes towards each test
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_budget_test.exs -- "testing/FR-916/S5 a lane-wide burst charges no test"
  Result: the generic `Steps` quarantine step passes `--gate precommit`; Lagrange's `prepush` list swaps in `--gate prepush` (`ops/lib/gates.ex`), and the step's cache key now holds the ledger stamp, head and dirty files.
- [x] 3.3 Add `.lagrange_flakes` to `ci/gate.gitlab-ci.yml`:
  - `cache:` is a list with the toolchain's entry plus `gatehouse-flakes.tsv`.
  - `before_script` and `after_script` use `!reference` to the existing scripts, plus a best-effort copy.
  - `prepush` extends `.lagrange_flakes`.

  Verify: `glab ci lint` on the file, or, where that is not available, a test that renders the merged prepush job from the YAML and asserts the cache list and the scripts. {no-behavior: CI wiring that carries a file the gate already reads}
  Fault-injection: .gitlab-ci.yml -- dropped `.lagrange_flakes` from the `prepush` job's `extends`
  Caught-by: ops/test/ci_flake_ledger_cache_test.exs -- "prepush caches the toolchain and the flake ledger"
  Fault-injection: ci/gate.gitlab-ci.yml -- removed `|| true` from the ledger copy in `after_script`
  Caught-by: ops/test/ci_flake_ledger_cache_test.exs -- "prepush restores the ledger before the gate and saves it after, best effort"
  Result: `glab` is not installed;
 `ops/test/ci_flake_ledger_cache_test.exs` renders the merged prepush job and asserts the cache list and both scripts. The YAML reader does not know `!reference`, so `Ops.CiYaml` reads it as a map for that test and for `ci_runs_the_gates_test.exs`.

## 4. Acts wait for the server and the page (framework, class 3)

- [ ] 4.1 Add `Lagrange.TestKit.Ack`:
  - a telemetry handler on `[:phoenix, :live_view | :live_component, :handle_event, :stop]`, attached at web kit start in `:test`, that sends `{:lagrange_ack, event, redirected?}` to the owner;
  - the lazily installed page listener that counts `phx_reply`;
  - `after_act/2` with `ack: false` and `expect: :event`.

  Add its kit `@surface` entry and the `docs/agents/testing-practices.md` row in the same commit. Verify: `verification/FR-1019/S5` in a browser test. The oracle is a handler that sets a mark after a delay.
- [ ] 4.2 The journey runner:
  - takes a before-count and reads the target's bindings per interaction;
  - waits for the ack and for the count to change, or for the next page to connect after a redirect or a navigation;
  - adds the connected wait to path visits and to the `:act` session setup;
  - honours `expect: :event` on an act for JS-hook pushes.

  Verify: `verification/FR-1019/S1` to `S4` and `S6` in browser journeys, `S2` with a `phx-target={@myself}` form and `S6` with a hook that pushes 300 ms after the last keystroke.
- [ ] 4.3 Before each act, the runner checks the visibility of the `shows:` selectors up to the next act. A selector already visible fails. `stays:` asserts after the act only. Verify: `verification/FR-1020/S1`, `S2` and `S3`.
- [ ] 4.4 Add the kit's `js_logger:` module, counting console errors and page errors per page guid. The runner and `after_act/2` fail past the test's budget (default 100, `console_errors:` tag), with an `on_exit` check. Kit contexts default to `reduced_motion: :reduce`. Verify: `verification/FR-1021/S1`, `S2` and `S3`.
- [ ] 4.5 Give each kit browser context an `x-forwarded-for` from `198.18.0.0/15`, allocated by counter, and add `Lagrange.TestKit.Browser.client_header/0`. Verify: `testing/FR-918/S1` with a throttle keyed through `LagrangeApp.RemoteIp.client/2`.

## 5. Private named tables and the reset row (framework, class 1)

- [ ] 5.1 Add the table lookup and the tag (design D6):
  - `Lagrange.Owner.table/1`, which returns the name outside `:test`;
  - `LagrangeTestKit.Owner.peek/0`, with no registration;
  - `table/1`, memoised per process on the `$callers` head;
  - `private_table!/1`;
  - the DataCase `private_tables:` tag.

  Verify: `testing/FR-910/S2` and `S3` with a scratch table.
- [ ] 5.2 Make Pacing and `AuthorizationLedger` reach their tables through `table()` on request paths (design D6):
  - `handle_cast({:confirm, ...})` carries the owner into its task.
  - `handle_info({:issued, ...})`, the sweep and `ready?` keep the named table.

  Verify: `testing/FR-910/S1` with two async pacing tests under `--repeat-until-failure 20`.
- [ ] 5.3 Add the `node_reset` row with the `async_only` qualifier keyed on an explicit `async: true` (design D6), with:
  - its anchor row;
  - an `instead:` pointing at the `private_tables:` surface entry;
  - `hygiene_node_reset` seeded with the existing hits.

  Verify: `testing/FR-911/S1`, `S2` and `S3`.
- [ ] 5.4 Add the `shared_takeover` row (`async_only`, design D6) for shared sandbox mode or owner and cluster DDL, with:
  - its anchor row;
  - an `instead:` pointing at `{:use, LagrangeTestKit.Shares}`;
  - `hygiene_shared_takeover` seeded with the existing hits.

  Verify: `testing/FR-911/S4` and `S5`.

## 6. Start and timing rows (framework, classes 4 and 5)

- [ ] 6.1 Add the body-scoped `{:call, ...}` form and the `unsupervised_start` row, which leaves `test_helper.exs` out. Add its anchor row, point `instead:` at `start_supervised`'s surface entry, and seed `hygiene_unsupervised_start`. Verify: `testing/FR-914/S1` and `S2`.
- [ ] 6.2 Add the `timing_budget` row on `:timer.tc`, with the `:perf` tag exemption through the existing tag mechanism. Add a held `:perf` tier to `tiers.exs`, which `Ops.TierLanes` runs with `--max-cases 1`. Add the anchor row, the `instead:` surface entry, and seed `hygiene_timing_budget`. Verify: `testing/FR-048/S4`, `S5` and `S6`, and `testing/FR-048/S1` to `S3` unchanged.

## 7. Repeat until failure (framework)

- [ ] 7.1 Add `SuiteChecks.repeat_runs/3` (design D8). `Repeat.packages/4` and `Repeat.product/3` give it changed, non-steady `*_test.exs` files only, print the cost bound, and rerun a failing iteration fresh at its seed. `GATEHOUSE_REPEAT_UNTIL_FAILURE` defaults to 10. Verify: `testing/FR-917/S1`, `S2` and `S3`, with a fixture test that fails on every tenth run and a fixture that fails only when state carries over in one VM.

## 8. Browser pool (framework)

- [ ] 8.1 Confirm one browser per lane and a fresh context per test. Verify: a two-test journey module run under the Playwright protocol log shows one browser launch and two `newContext` calls. {no-behavior: checks existing pooling, no code change expected}

## 9. Docs (framework)

- [ ] 9.1 Add these to `docs/agents/testing-practices.md`:
  - next to P13 (`:21`), a section on the flake ledger, the budget, bursts and repeat until failure;
  - a "sync point" practice: a process with periodic work exposes a synchronous `*_now` call, such as `StageLeases.tick_now/1`, and a test calls it before it asserts on, or kills, that work (design D10);
  - a "net of a baseline" line for `:perf` bounds.

  Verify: `mix openspec.check` doc references. {no-behavior: docs for gate behaviour specified in FR-915 to FR-917 and FR-048, plus guidance for a class no row can match}

## 10. axonn adoption (follow-up, axonn repo, after the pin bump)

- [ ] 10.1 Replace `shared_helpers.ex`'s `written_here/0` with the kit's, and migrate bare counts. Each migration lowers `hygiene_unscoped_count`. Verify: the axonn suites that used the local helper.
- [ ] 10.2 Take `private_tables: [Pacing]` in the async modules that called `Pacing.reset/0`, then drop the `# Sync:` from the frame TLS handshake test (258162786). Verify: the handshake test passes under `--repeat-until-failure 20` with those modules in the same run, through the Caddy path.
- [ ] 10.3 Remove the local journey waits that the ack makes redundant, including the one 3044856ba added, and rename any `axonn_owner` reads. Verify: the axonn browser journeys pass under `GATEHOUSE_REPEAT_UNTIL_FAILURE=10`.
- [ ] 10.4 Drop BrowserCase's per-test `x-forwarded-for` in favour of the kit's, and add `expect: :event` to the debounced editor's acts. Verify: the auth-throttled journeys and the editor journeys pass under `GATEHOUSE_REPEAT_UNTIL_FAILURE=10`.

## Pass 2 answers (deflake-lane root causes, 2026-10-30)

- **Class 1, shared sandbox in async modules.** Folded into FR-911 as a
  second `async_only` row (task 5.4). A wrapper helper is matched where it
  is defined.
- **Class 2, committed leftovers and settle theft.** D1 confirmed. The
  unattributed default is now report-and-record: the settle passes, the
  ledger charges the worker, and a push touching that worker fails
  (FR-076/S7, FR-915/S4, FR-916/S6). Failing the settle would blame
  whichever test settles next. The `committing_jobs` cleanup is a
  dependency (task 0.1).
- **Class 3, cluster DDL in async modules.** The DDL half of the task 5.4
  row. The fix it names is `async: false` with `shares: [:pg_cluster]`.
- **Class 4, unscoped global reads.** Confirms FR-912 and FR-913. Nothing
  new.
- **Class 5, wall-clock deadlines.** Confirms FR-048. Adds net-of-baseline
  (FR-048/S6, task 9.1).
- **Class 6, node-global allowances.** New FR-918 (task 4.5). axonn drops its
  BrowserCase header (task 10.4).
- **Class 7, host starvation.** New verification/FR-1021: a console budget
  and a reduced-motion default (task 4.4).
- **Class 8, tooling.** Rebase first (task 0.1). D3's reuse record and D8
  are updated.
- **Class 9, missing sync point.** Guidance only (D10, task 9.1).
- **Class 10, unreproduced.** Treated as data. It led to the lane-wide burst
  rule (FR-916/S5).
- **Pass-1 risk: the debounced editor's push.** Resolved by `expect: :event`
  per act (FR-1019/S6, tasks 4.2 and 10.4). Treating any `phx-hook` as a
  binding was rejected.
