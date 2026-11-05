## Why

A flaky test is found in four places and counted in none.
MEASURED 2026-11-06:

- The seed-repeat of a push (`testing/FR-009`) names a test whose
  outcome follows the seed and fails the step; the name is printed and
  lost.
- `mix gatehouse.flake` (`testing/FR-1047`) reproduces failures under
  load for one investigation; its results live in that change's design.
- The quarantine tag (`Gatehouse.Tests.Quarantine`) needs an owner and
  a date and expires after 14 days, but the owner is a free string, a
  tag says nothing about the flake behind it, and nothing says when a
  quarantined test has become steady. No test in the suites is
  quarantined today; the 9 tags in the tree are fixtures of the
  quarantine module's own test.
- A gate step that failed and then passed on the same head counts in
  the catch ledger as one failure and one success: the ledger cannot
  tell a flake from a fix, so first-pass rates and escaped defects in
  `report-cost-speed-and-quality-each-week` would count flakes as both.

Without a ledger there is no flake rate per test, no owner to send a
flaky test to, and no guardrail on the weekly report.

## What Changes

- **A flake ledger in the event file.** A `flake` event, keyed by test
  file and test, is written by the recorder when a test fails under a
  closure key that has a recorded pass, by the seed-repeat, by `mix
  gatehouse.flake`, and by the quarantine lane; a `step_flake` event
  when a gate step fails and then passes on the same tree with nothing
  changed (`testing/FR-1083`).
- **Owned quarantines.** A quarantine tag's owner is a handle or an
  open change; a tag whose owner change is archived is refused like an
  expired one. The check records each tag once as a `quarantined`
  event with its owner and expiry, warns when the test has no flake
  event, and names a test that passed 10 quarantine-lane runs in a row
  as releasable (`testing/FR-1084`).
- **Flake rate per test.** `mix gatehouse.flake.rate` prints flakes per
  run over 28 days for each test with a flake, from the flake events
  and a per-test weekly run count the recorder keeps. A test over the
  threshold is a `flake` warning that needs a row in the warnings
  register (`verification/FR-1123`). A test that flaked on the base
  before a landing and fails in that landing's run is quarantined for
  the landing instead of refusing it (`testing/FR-1085`).

## Non-Goals

- Fixing any flake: `name-the-load-flakes-and-fix-them-at-their-causes`.
- Retrying a failed test to make a gate pass. A flake is a defect in
  the test; nothing here reruns a test to hide one.
- Changing the quarantine tag's syntax, the 14-day limit or the cap.
- A flake dashboard. The weekly report of
  `report-cost-speed-and-quality-each-week` shows the rate.

## Metric

- Flakes with a ledger row: 0 today (seed-repeat names are printed and
  lost); target every seed-repeat finding and quarantine-lane failure.
- Quarantined tests past their expiry: 0 today, kept at 0 by the
  existing check.
- Landings refused by a test that had flaked on the base before them:
  not counted today; target 0.

## Risks and decided questions

Decided by the orchestrator on 2026-11-06, each with its rationale in
the design:

- **Run counts**: a per-test weekly counter beside the test stores, not
  an event per test run (design D6).
- **Threshold**: 2 or more flake events in 28 days, or 1% or more over
  at least 20 runs, configurable (design D7).
- **Landing past a failing test**: only when that test has a flake
  event on the base from before the lane's first commit; a test that
  first fails on the lane's own diff blocks (design D8).
- **Owner**: a handle or an open change; an archived owner change
  expires the tag (design D9).
- Risk: the `testing` spec is already 160,060 bytes against its
  160,000-byte row (MEASURED 2026-11-06, a warning of `mix
  openspec.check` on `main`). This change's delta is kept to about
  3.8K, and it depends on `split-the-testing-capability`, which brings
  `testing` to about 130K, so it archives after the split and the
  ceiling is not raised. If the split's rule for gate requirements
  (its design D3) claims any of these, they move to `gates` with their
  ids.
- Risk: the recorder's flip detection needs a failure on a key with a
  recorded pass. A pass recorded before a dependency changed has a
  different key, so a real regression is not called a flake.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1083` to `testing/FR-1085`.

## Impact

- `gatehouse`: `Gatehouse.Tests.Recorder`, `Gatehouse.Tests.Repeat`,
  `Gatehouse.Tests.Quarantine`, `Gatehouse.Tests.Store`, `mix
  gatehouse.quarantine`, `mix gatehouse.flake.rate` (new), and `mix
  gatehouse.flake` once `name-the-load-flakes-and-fix-them-at-their-causes`
  ships it.
- `gatehouse_openspec`: the landing queue of
  `land-every-lane-through-one-queue` gains the quarantine of design D8,
  graded by `testing/FR-1085/S3` in its `land_queue_test.exs`.
- The warnings register of `keep-main-clean-at-each-landing` gains a
  `flake` step. The register and the landing queue are lane-only today;
  their tasks wait for them.

## Consumers

- Axonn, Reelsberry, RESHER: their suites run under the same recorder
  and quarantine check. Cost: none until a test flakes; then a flake
  event and, over the threshold, a warning that needs a register row.
  Escape hatch: `tests: [flake: [enabled: false]]` stops the rate
  warning; the ledger keeps recording.
