## Why

`git commit` hands its hook the author of the commit in `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL` and `GIT_AUTHOR_DATE`. The commit gate removes only the variables that name a repository (`packages/gatehouse/lib/gatehouse/commit_gate.ex:26`), so each test it starts inherits the rest, and a repository a test makes records the hook's author in place of the one the test set. On 2026-12-30 one RESHER commit was lost to it after 41 minutes of checks, and a test of `lagrange_loop` that reads the author of its own commits is red for the same reason. The same tests are green outside the hook.

## What Changes

- **`testing/FR-12280`**: the commit gate removes every variable git sets for its hook before it starts the first step. It reads the author before that, for the commit it judges.

## Non-Goals

- The variables that name a repository, which the gate removes already (`testing/FR-1344`), and what a package test VM removes for itself (`testing/FR-9160`).
- A change to a test: the gate is the one place that starts them from the hook.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-12280`, which completes `testing/FR-1344`.

## Impact

- `gatehouse`: `packages/gatehouse/lib/gatehouse/commit_gate.ex`.

## Consumers

- Every product whose commits run the commit gate.
  Cost: a step that read the author of the commit from the environment finds none.
  Escape hatch: such a step reads `git var GIT_AUTHOR_IDENT`, which answers from the git config.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Commits refused in a day for the hook's own variables | 1 | 0 |
