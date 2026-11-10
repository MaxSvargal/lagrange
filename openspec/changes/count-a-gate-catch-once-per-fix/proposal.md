## Why

`mix gatehouse.report` (`verification/FR-079`, `Gatehouse.Report`) already proposes demoting or deleting a step that caught nothing in eight weeks. Its count of catches is too coarse to act on in either direction:

- Every `failed` or `warned` row is a catch. An agent that reruns precommit five times on one defect gives the step five catches, so a step that mostly catches retries looks valuable.
- A failure that passes on the same tree, an environment or tool flake, also counts as a catch. A flaky step is kept for its flakes, and nothing asks for the flake to be fixed.
- The report only moves steps down. A prepush or nightly step that keeps catching defects precommit let through is never proposed for moving up, though catching earlier costs a lane a round trip less.

The ledger now has 64,018 rows over nine days (`record-agent-work-in-one-event-shape`, MEASURED 2026-11-06), so the report runs on real volume. `gate_step` events carry the lane (`verification/FR-1127`), which lets the report follow one step through one lane's attempts.

## What Changes

- A `gate_step` event carries the working-tree hash its step ran on. `run_with_ledger/3` already computes it.
- The report counts one catch per unbroken run of failures that ends in a pass on a changed tree in the same lane. A failure that is followed by a pass on the same tree is a flake, listed separately, and a step that has only flakes gets "fix the flake" as its proposal.
- The report proposes promoting a step one tier when it has two or more catches and runs no slower than the target gate's slowest step. Steps run side by side, so such a promotion adds no wall time.
- Rows with no lane or tree keep today's count, so older ledger rows still contribute.

## Non-Goals

- Changing any gate list automatically. The report proposes, and an orchestrator applies a change through a gate-configuration patch (standing permission 3), as today.
- Test-level flakes. `keep-one-flake-ledger-and-owned-quarantines` covers those.
- The weekly cost and quality report (`report-cost-speed-and-quality-each-week`). It can read these counts once both have landed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: MODIFIED `verification/FR-079`, catches as `verification/FR-1184` counts them plus promotions; ADDED `verification/FR-1184`, one catch per fix with flakes kept apart, and `verification/FR-1185`, a promotion proposal.

## Impact

- `packages/gatehouse/lib/gatehouse/report.ex`: the catch count, flakes, promotion.
- `packages/gatehouse/lib/gatehouse/catches.ex`: a `tree` field in `gate_step` events.
- `packages/gatehouse/lib/gatehouse/gates.ex`: passes the tree it already hashes to `Catches.record/4`.
