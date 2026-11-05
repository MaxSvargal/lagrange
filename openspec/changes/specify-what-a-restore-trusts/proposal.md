## Why

Task 3.2 of `specify-the-core-before-more-tooling` listed the hosting
package's public modules that cite no `hosting` or `hosting-routing`
requirement (`../specify-the-core-before-more-tooling/residue/hosting.md`).
The first group is what a restore of a hosted application's store trusts:
when a capture counts as complete, what a restore checks before it
overwrites live data, which captures retention keeps, and that a publish
migrates only after its snapshot completed. `StoreSnapshots` is tested,
but its tests cite `sandbox/FR-227` and `sandbox/FR-228`, which no spec
holds. It comes first because a wrong answer here loses a customer's data,
the harm the product rule ranks highest.

## What Changes

- `hosting/FR-003`: a capture completes only with its size and digest,
  and a capture that fails says why.
- `hosting/FR-004`: a restore overwrites a store only from a completed
  capture whose file still matches, and can itself be undone.
- `hosting/FR-005`: retention keeps the newest captures of each
  environment and never reaps one that may still be running.
- `hosting/FR-006`: a publish applies no migration unless its snapshot
  completed.

Residue only: the snapshot states and attributes stay in the Ash
declaration.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `hosting/FR-003` to `hosting/FR-006`.

## Impact

- `packages/lagrange_hosting` tests: `store_snapshots_test.exs` and
  `deployment_snapshot_gate_test.exs` move from `subject:` to
  `scenario:` tags.
- No `lib` change.

## Non-Goals

- Dropping stores nobody claims, and the other groups in the residue list.
- Draining withheld contractions.

## Consumers

- People reading the hosting spec.
  Cost: none; the behaviour exists.
  Escape hatch: none needed.
- Products are not affected.
