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

## Risks and open questions

- **Q1. What counts as a run for the rate?** Recommended: a per-test
  run count per ISO week, kept by the recorder in a store beside the
  durations (`<prefix>-runs`), not one event per test run, which would
  add tens of thousands of lines per suite run to the event file.
- **Q2. The threshold.** Recommended: a test is flaky when it has 2 or
  more flake events in 28 days, or a rate of 1% or more over at least
  20 runs. Both numbers are `tests: [flake: [min_events: 2, rate: 0.01,
  min_runs: 20]]` in `.gatehouse.exs` and start as ratchets in
  `ops/baselines/metrics.tsv`.
- **Q3. When does a landing go ahead past a failing test?** Recommended:
  only when the same test has a flake event on the base from before the
  landing's first commit. The landing then quarantines it with the
  landing's change as owner and a 14-day expiry, and the quarantine
  lane keeps running it. A test that first flips on the landing's own
  diff blocks as today, because the diff may have caused it. This keeps
  the person's work flowing and never lets a new failure through.
- **Q4. Owner as a change or a person.** Recommended: either. A handle
  keeps working as today; an owner that names a change ties the
  quarantine to that change's tasks, and an archived owner change
  expires the tag.
- Risk: the `testing` spec is already 160,060 bytes against its
  160,000-byte row (MEASURED 2026-11-06, a warning of `mix
  openspec.check` on `main`). These three requirements add about 6K
  when archived. If
  `split-the-testing-capability` archives first, the ids move with the
  gate requirements it moves; if this archives first, the ceiling row
  is raised by the archive commit with this change named.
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
- The warnings register of `keep-main-clean-at-each-landing` gains a
  `flake` step; the landing queue of `land-every-lane-through-one-queue`
  gains the quarantine of Q3. Both are lane-only today; their tasks
  wait for them.

## Consumers

- Axonn, Reelsberry, RESHER: their suites run under the same recorder
  and quarantine check. Cost: none until a test flakes; then a flake
  event and, over the threshold, a warning that needs a register row.
  Escape hatch: `tests: [flake: [enabled: false]]` stops the rate
  warning; the ledger keeps recording.
