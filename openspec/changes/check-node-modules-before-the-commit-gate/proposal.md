## Why

On 2026-12-09, a person commit in a RESHER worktree ran `precommit` for 13 minutes and failed in RESHER's test helper, line 162 ("Could not find Playwright in `./assets`"). The worktree had no `assets/node_modules`. The commit gate recorded the red verdict on that tree.

After `npm ci` installed the packages, the same tree still failed at once with "the recorded precommit verdict on this tree is red" (`packages/gatehouse/lib/gatehouse/commit_gate.ex:40`). The verdict record keeps the last row of a tree, and only an `inconclusive` row is skipped (`packages/gatehouse/lib/gatehouse/verdicts.ex:67`). The only way out was to commit a different tree.

The hand-back already refuses a lane whose tracked `package.json` directory has no `node_modules` (`packages/gatehouse/lib/gatehouse/handback.ex:101-117`, `testing/FR-1295`). The commit gate has no such check.

## What Changes

- **`testing/FR-1839`: the commit gate checks installed packages before it runs.**
  - Before it judges a tree with no recorded verdict, the commit gate runs the check the hand-back runs.
  - When a tracked `package.json` directory of the installed set has no `node_modules`, the gate refuses the commit at once, records no verdict and names the fix (`npm ci --prefix <dir>`).
  - The check moves to a shared function used by both callers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1839` (added).

## Non-Goals

- Clearing red verdicts by hand. A refused commit records nothing, so nothing needs clearing.
- Installing packages from the gate. Installing downloads code. The person or `mix gatehouse.lane.new` installs.

## Metric

- `commit_gate_reds_from_missing_node_modules`: red precommit verdicts whose first finding names a missing node package, per 21 days across Lagrange and products.
  - Baseline: 1 on 2026-12-09 (RESHER `tier156s`).
  - Target: 0.
  - Guard: the check adds under 50 ms to a commit.

## Impact

- `packages/gatehouse/lib/gatehouse/commit_gate.ex`: the check before judging.
- `packages/gatehouse/lib/gatehouse/handback.ex`: `installed/1` moves out to be shared.
- Products: none has to change.
