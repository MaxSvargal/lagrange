## Why

axonn's last weeks of red pushes came from five flake classes, and each one
is a platform gap that every generated app inherits:

1. Tests share node-global state.
2. Tests count rows other tests committed.
3. Waits pass before the act has happened.
4. Drains run other tests' jobs.
5. Tests check wall-clock timing on a loaded machine.

The lane runner already retries a failed test alone. A test that passes on
the retry is printed and then forgotten, so nothing ever forces a fix. This
change makes each class impossible or caught by a mechanical check, and
records every pass on retry in a ledger that a gate acts on.

## What Changes

- **Node-global state.** A test can take a private copy of a library's named
  ETS table through a `private_tables:` tag. The copy belongs to the test and
  is seen only by the processes that run as it. Library tables resolve
  through `Lagrange.Owner`, which outside `:test` returns the name itself.
  A new hygiene row refuses a node-wide reset in a module that declares
  `async: true`: `:ets.delete_all_objects`, `:persistent_term.put` or
  `erase`, a listed library `reset`, `Req.Test.set_req_test_to_shared` or
  `Mox.set_mox_global`. A second row refuses, in the same modules, a shared
  sandbox owner or mode and cluster DDL (`CREATE`/`DROP TRIGGER`,
  `DROP DATABASE`, `DROP ROLE`). `async: false` with a `# Sync:` reason
  (`testing/FR-081`) stays the fallback, with `shares: [:pg_cluster]` for
  DDL.
- **Node-global allowances.** Each browser context the kit opens sends its
  own client address in `x-forwarded-for`, so a throttle keyed by client
  address does not count every test as one client.
- **Unscoped DB reads.** The test kit gains `written_here/0`, the SQL
  predicate "this test's open transaction wrote the row", which comes from
  axonn. It also gains a count helper scoped by that predicate. A new
  hygiene row refuses a count over a bare resource or table that has no
  tenant, scope or `written_here`.
- **Waits that pass too early.** A test-only telemetry handler on LiveView
  and LiveComponent `handle_event` stops tells the test when the server has
  handled an event. A client-side counter of event replies tells it when the
  reply reached the page. A journey's browser interaction, and a public kit
  helper for PhoenixTest tests, waits for both whenever the target carries a
  `phx-` event binding. A journey `shows:` that was already visible before
  its act fails, and `stays:` is the escape hatch. A test whose pages flood
  the console fails at its next interaction, and pages open with reduced
  motion.
- **Shared jobs.**
  - While Oban drains from a test, FairEngine fetches only the test's own
    jobs, using the drainer's process flag. Production SQL stays the code
    under test everywhere else.
  - The kits stage only their own scheduled jobs.
  - A settle that ends with unowned committed jobs reports them and passes.
    The lane runner records them against their worker, and a push that
    touches a worker with repeated unattributed jobs fails.
  - The owner meta key becomes `lagrange_owner`.
- **Unsupervised starts.** A new hygiene row refuses a named or unlinked
  process start in a test or setup body.
- **Wall-clock timing.** A new hygiene row refuses `:timer.tc` in a test
  outside a new quiet `:perf` tier. A `:perf` bound is net of a baseline.
- **Flake ledger.** Every pass on retry, including the passing part of a
  partial retry, appends a row to `gatehouse/flakes.tsv` under the git common
  dir. Each row is keyed by test module and name, plus the test file's blob
  id. The `quarantine` step reports a test that passed on retry twice in 14
  days on its current blob, leaving out lane runs in which three or more
  tests passed on retry together. Prepush fails on it only when the push touches
  the test's file or closure, or the rows came from this branch. CI carries
  the ledger through a best-effort job cache.
- **Repeat until failure.** The push repeat check runs the branch's changed
  `*_test.exs` files with `--repeat-until-failure`, packages included. A
  failing iteration is rerun fresh at its seed before it can block.
- **Browser pool.** Verify that each lane uses one browser, with a fresh
  context per test.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`:
  - private per-test tables and the reset row
  - the kit's own-row predicate and count, and the unscoped-count row
  - the unsupervised-start row and the shared-sandbox and DDL row
  - a per-test client address for browser contexts
  - the flake ledger, the flake budget, and repeat until failure
  - FR-076 (a drain runs only the caller's jobs)
  - FR-048 (the timing row and the `:perf` tier)
- `verification`:
  - the act's server-and-page ack wait and the public helper
  - the refusal of a `shows:` that was already visible before its act
  - the per-test console-error budget and reduced motion

## Impact

Code:

- `packages/gatehouse`: lanes, catches, quarantine, repeat and suite
  checks.
- `packages/lagrange_test_kit`: owner, queries, data case and tiers.
- `packages/lagrange_resource`: the `Lagrange.Owner` table seam.
- `packages/lagrange_kernel`: FairEngine's drain-time fetch, the owner meta
  key, and the platform kit's settle.
- `packages/lagrange_engine`: the engine kit's drain.
- `packages/lagrange_hosting`: Pacing and the authorization ledger.
- `packages/lagrange_test_kit_web`: the journey runner and the ack helper.
- `packages/lagrange_gen`: the test hygiene rows.

Other:

- Lagrange `ops/lib/gates.ex`.
- `ci/gate.gitlab-ci.yml`.
- `docs/agents/testing-practices.md`.
- A follow-up adoption group in axonn.

## Non-Goals

- Fixing any one flaky test. The axonn migrations are a follow-up group in
  tasks.md.
- Retrying more, or quarantining automatically.
- A shared server for the ledger.
- Port isolation, which the lane runner's per-lane free ports already
  provide.
- Per-test copies of `:persistent_term` or of app env, which
  `LagrangeTestKit.Config.with_config/2` covers (`testing/FR-025`).
- Rebalancing lanes. The gates already split affected runs by recorded
  duration (`Lanes.affected_lanes/3`), and `--full` is a manual run.
- Skipping contract graders by closure. It would need both a recording half
  (selection and store on each contract lane) and the graders in the
  dependency graph, whose globs exclude `openspec/changes/*/contract/**`.
  That is a separate change.

## Consumers

- axonn: `apps/axonn_web/test/support/shared_helpers.ex` defines
  `written_here/0` and the counts scoped by it today, and `ops/lib/lanes.ex`
  runs its lanes through `Gatehouse.Tests.Lanes`.
- Reelsberry: its suites use the same kit and lane runner after its next
  pin bump.

Cost:

- a table seam in `Lagrange.Owner`
- a test-only telemetry handler, a page listener and a console counter
- five hygiene rows
- a ledger file
- a drain-time clause in FairEngine's fetch

Escape hatch:

- A test can run serially with a `# Sync:` reason instead of taking a
  private table.
- An interaction can pass `ack: false`, and `stays:` replaces `shows:`.
- A `console_errors:` tag raises a test's budget, and a journey's browser
  options replace the client address and reduced motion.
- A flaky test can be quarantined with an owner and a date.
- `GATEHOUSE_FLAKE_BUDGET=off` turns the budget into a report.
- `GATEHOUSE_REPEAT_UNTIL_FAILURE=0` turns the repeat off.
