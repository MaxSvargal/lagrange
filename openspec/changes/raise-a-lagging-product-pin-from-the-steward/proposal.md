## Why

A product's loop runs the Lagrange code its `mix.lock` pins
(`Lagrange.Loop.Pin`, `coding-loop/FR-319`). Every platform fix reaches
the product only when its pin moves. Two paths move it today, and both
run inside the product's own watch, on the product's own pin:

- `Lagrange.Loop.PinBump` (`coding-loop/FR-653`,
  `packages/lagrange_loop/lib/lagrange/loop/pin_bump.ex:39`) moves the pin
  to each new `stable-*` tag, and a tag is cut only when green main and
  the canary agree (`deployment/FR-487`);
- `raise-a-consumers-pin-after-a-green-platform-main`
  (`platform/FR-317`, `coding-loop/FR-625`, approved, on
  `land/train-1121L`) raises the pin after each green main, from the
  consumer's watch.

A product whose pin predates these paths never runs them, and a product
for which no stable tag is cut never moves. Nothing says how far behind
a pin may fall. This change has the steward, which runs from Lagrange
main on the host, count each product's lag and open the raise itself
past a ceiling.

## Evidence

Measured 2026-11-21 on dev1 from the loop database `lagrange_loop_dev1`
and the watch journals:

- RESHER runs its loop on its Lagrange pin `f9c5b90d`, 112 commits
  behind Lagrange main. The fixes drafted the same day for prerequisites,
  stream holds, test edits, hold lifts and restarts
  (`wait-for-a-prerequisite-on-the-base-without-a-turn`,
  `hold-a-stream-only-for-the-parks-its-agents-caused`,
  `accept-the-test-edits-a-change-declares`,
  `lift-holds-and-restart-failed-loops-on-their-own`) reach RESHER only
  when that pin moves.
- RESHER, last 72 h: 59 task runs, 1 converged, 25 failed, 10 stalled,
  4 refused, 15 waiting. Lagrange, on its own main: 139 runs, 76
  converged.

## What Changes

- **The steward reads each product's pin lag (`coding-loop/FR-721`).**
  Each steward pass, for each repository its policy names whose base
  `mix.lock` pins Lagrange by git, counts the commits between the locked
  commit and Lagrange's green main (the mirror's `green` ref, else
  `main`) and appends one `pin_lag` event. `status` and `metrics` show
  the lag per product.
- **Past a ceiling the steward raises the pin (`coding-loop/FR-722`).**
  When the lag is over `pin_lag_max` (default 50 commits) and no pin
  raise or pin bump of that repository is open, the steward starts one
  raise of the repository's pin to the green sha through the path of
  `coding-loop/FR-653` (`mix lagrange.upgrade SHA --json` on
  `lagrange-pin/<sha>` cut from the base head, graded by the product's
  `finish_gate`, landed through its land queue or train). A red raise
  leaves the pin and keeps one item keyed `pin-raise:<repo>` naming the
  sha, the failing step and its last lines; that sha is not tried again,
  the next green one is. A repository whose estate raise mode is
  `manual` gets the item and no raise.

## Non-Goals

- Raising on every green main; `coding-loop/FR-625` does that from the
  consumer's watch once the consumer runs it.
- Cutting stable tags (`deployment/FR-487`).
- Pins of other git dependencies than Lagrange.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-721` and `coding-loop/FR-722` (added).

## Metric

- RESHER pin lag behind Lagrange main: 112 commits on 2026-11-21.
  Target: at or under `pin_lag_max` (50) at every steward pass after the
  first raise lands.
- Raises started by the steward and their outcome per week: no baseline.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Steward` (the lag read and the start),
  `Lagrange.Loop.PinBump` (a sha target beside a tag),
  `Lagrange.Loop.Config` (`pin_lag_max`), `Lagrange.Loop.Steward.Metrics`.
