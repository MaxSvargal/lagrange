## Why

Ratchets only fall when someone runs `--write`, unused surface is found
only when someone asks, in-range bumps wait for an advisory, and maps
drift. Each job has a task; nothing runs them together.

Depends on: `report-complexity-ceilings`, `delete-the-unused-public-surface`,
`check-the-products-at-lagrange-head`, `audit-dependencies-in-the-gate`,
`generate-the-codemap`, `classify-callers-from-the-compiler` (the `dead`
class), `check-declared-against-used-registries` (the registry report).

## What Changes

- `mix lagrange.maintain` creates a local branch `maintenance/<date>` and
  runs, each as its own commit:
  - every ceiling `--write` (lowering only);
  - `mix deps.update` within the lock's ranges, then `precommit`;
  - `gatehouse.codemap --write`;
  - a report of new unused surface rows and of the canary's result.
  - `package_surface` and `registries` in report mode, then one commit
    per mechanical deletion: each function classed `dead` with no caller
    in the canary's products is deleted, compiled and gated alone, and its
    baseline row dropped; a deletion that breaks a gate is left out and
    named. Stale rows drop through `--write` (`testing/FR-303`).
  - Test-only accessors, own-package functions and registry rows are
    reported, never changed: each needs a person's choice.
- It ends with a summary file listing each commit and anything that failed.
- It never pushes or merges. A failed step leaves its commit out and says
  why.
- `--json` prints the summary as one JSON object (branch, commits, failed
  steps with reasons) for a scheduler or CI to read.
- Lagrange ships the task only, with no schedule. Each product chooses when
  and how to run it: a local scheduled task, a cloud routine or a CI job
  (user, 2026-10-29).
- A run on a day whose `maintenance/<date>` branch exists fails naming the
  branch and changes nothing; a run with a dirty working tree fails before
  creating the branch.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-302`, a maintenance pass proposes ratchet,
  dependency and map updates on a local branch and never publishes them.

## Impact

One mix task.

## Consumers

- axonn and Reelsberry: run the same task through their gatehouse config,
  on a schedule each chooses.

Cost: one task. Escape hatch: delete the branch.
