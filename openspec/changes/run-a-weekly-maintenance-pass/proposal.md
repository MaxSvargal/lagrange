## Why

Ratchets only fall when someone runs `--write`, unused surface is found
only when someone asks, in-range bumps wait for an advisory, and maps
drift. Each job has a task; nothing runs them together on a schedule.

Depends on: `report-complexity-ceilings`, `delete-the-unused-public-surface`,
`check-the-products-at-lagrange-head`, `audit-dependencies-in-the-gate`,
`generate-the-codemap`.

## What Changes

- `mix lagrange.maintain` creates a local branch `maintenance/<date>` and
  runs, each as its own commit:
  - every ceiling `--write` (lowering only);
  - `mix deps.update` within the lock's ranges, then `precommit`;
  - `gatehouse.codemap --write`;
  - a report of new unused surface rows and of the canary's result.
- It ends with a summary file listing each commit and anything that failed.
- It never pushes or merges. A failed step leaves its commit out and says
  why.
- The scheduled-tasks routine runs it weekly in each repo; the owner
  reviews the branch.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-302`, a maintenance pass proposes ratchet,
  dependency and map updates on a local branch and never publishes them.

## Impact

One mix task, one scheduled routine per repo.

## Consumers

- axonn and Reelsberry: run the same task through their gatehouse config.

Cost: one task. Escape hatch: delete the branch.
