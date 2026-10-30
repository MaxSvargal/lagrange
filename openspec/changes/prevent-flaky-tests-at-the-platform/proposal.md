## Why

axonn's last weeks of red pushes came from five flake classes, and each one
is a platform gap that every generated app inherits:

1. Tests share node-global state.
2. Tests count rows other tests committed.
3. Waits pass before the act has happened.
4. Settles run other tests' jobs.
5. Tests check wall-clock timing on a loaded machine.

The lane runner already retries a failed test alone. A test that passes on
the retry is printed and then forgotten, so nothing ever forces a fix. This
change makes each class impossible or caught by a mechanical check, records
every pass on retry, and puts the time those flakes cost back into the
suites.

## What Changes

- **Node-global state.** A test can take a private copy of a library's named
  ETS table. The copy belongs to the test, is seen only by the processes that
  run as it, and is gone when the test ends. Library tables resolve through
  `Lagrange.Owner`, which is a no-op outside `:test`. A new hygiene row
  refuses a node-wide reset in an async test module: `:ets.delete_all_objects`,
  `:persistent_term.put` or `erase`, or a `test-only` `reset/0`.
  `async: false` with a `# Sync:` reason (`testing/FR-081`) stays the
  fallback.
- **Unscoped DB reads.** The test kit gains `written_here/0`, the SQL
  predicate "this test's open transaction wrote the row", which comes from
  axonn. It also gains a count helper scoped by that predicate. A new
  hygiene row refuses an unscoped count or aggregate in a test.
- **Waits that pass too early.** In `:test`, the shell's sandbox stage
  counts each LiveView event the server handles and pushes the count to the
  client. Each browser act in a journey, and a public kit helper for
  PhoenixTest tests, waits until that count passes its value from before the
  act, using the driver's own wait. A journey `shows:` that already matched
  before its act fails, naming the selector.
- **Shared jobs and processes.** The kernel's `Lagrange.Platform.Test.settle`
  and the engine kit's drain run and count only the calling test's jobs,
  through FairEngine's `:test` fetch. A new hygiene row refuses a process
  that a test starts outside its supervision.
- **Wall-clock timing.** A new hygiene row refuses `:timer.tc` and elapsed
  wall-time asserts in tests. The fix is to compare costs relatively or to
  move the check to a quiet tier.
- **Flake ledger.** Every pass on retry appends a row to
  `gatehouse/flakes.tsv` under the git common dir, which every worktree
  shares. CI copies the file through the job cache. Prepush fails when a
  test has passed on retry twice in 14 days since its file last changed,
  unless the test is quarantined (`testing/FR-050`). The push repeat check
  also runs the branch's changed and new test files with
  `--repeat-until-failure`.
- **Speed.**
  - `--full` lanes split by recorded duration instead of ExUnit's
    count-based `--partitions`.
  - Lagrange's contract lanes skip a grader whose closure already has a
    recorded pass.
  - The browser pool's one-browser-per-lane, fresh-context-per-test
    behaviour is verified.
  - The fixes above shrink the `sync` ceiling.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`:
  - private per-test copies of named tables, and the reset row
  - the kit's own-row predicate and count, and the unscoped-count row
  - the settle that runs only the caller's jobs
  - the unsupervised-start and timing rows
  - the flake ledger, the flake budget, and the repeat-until-failure run
  - the duration-split full run, and the contract-lane skip
- `verification`:
  - the journey act's server-ack wait and the public ack helper
  - the refusal of a `shows:` that held before its act

## Impact

Code:

- `packages/gatehouse`: lanes, store, repeat and suite checks.
- `packages/lagrange_test_kit`: owner, queries and data case.
- `packages/lagrange_resource`: the `Lagrange.Owner` table seam.
- `packages/lagrange_kernel`: FairEngine's `:test` fetch and the platform
  kit's settle.
- `packages/lagrange_engine`: the engine kit's drain.
- `packages/lagrange_hosting`: the Pacing, authorization ledger, refusal
  collector and secrets tables.
- `packages/lagrange_web_kit`: the shell's sandbox stage.
- `packages/lagrange_test_kit_web`: the journey runner and the ack helper.
- `packages/lagrange_gen`: the test hygiene rows.

Other:

- Lagrange `ops/lib/lanes.ex`.
- `ci/gate.gitlab-ci.yml`.
- `docs/agents/testing-practices.md`.
- A follow-up adoption group in axonn.

## Non-Goals

- Fixing any one flaky test. The axonn migrations are a follow-up group in
  tasks.md, and other apps adopt on their next pin bump.
- Retrying more. The single retry stays and now feeds the ledger; there is
  no automatic quarantine.
- A shared server for the ledger. The ledger is a file beside the catch
  ledger (`verification/FR-078`), carried through CI by the job cache.
- Port isolation, which `Lanes.ports/0` already provides.
- Per-test copies of `:persistent_term` or of app env, which
  `LagrangeTestKit.Config.with_config/2` already covers (`testing/FR-025`).

## Consumers

- axonn: `apps/axonn_web/test/support/shared_helpers.ex` defines
  `written_here/0` and the counts scoped by it today, and `ops/lib/lanes.ex`
  runs its lanes through `Gatehouse.Tests.Lanes`.
- Reelsberry: its suites use the same kit and lane runner after its next
  pin bump.

Cost: a table seam in `Lagrange.Owner`, an ack hook in the test-only sandbox
stage, five hygiene rows, a ledger file, and a scoped `:test` fetch in
FairEngine. Escape hatch: a test can skip the private table and run serially
with a `# Sync:` reason. A journey act can pass `ack: false`. A flaky test can
be quarantined with an owner and a date. `GATEHOUSE_FLAKE_BUDGET=off` turns
the budget step into a report.
