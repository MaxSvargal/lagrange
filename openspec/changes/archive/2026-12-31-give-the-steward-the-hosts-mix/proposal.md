## Why

On 2026-12-30 the steward of the check host 178 refused the finished RESHER lane `rsscr-1230`: its landing ended with "the dependency is not available" for every dependency of the product. The steward's account starts its commands through `lagrange-as`, whose `mise exec` puts the toolchain first on PATH, and each loop account gets the mix of the host back in front by a link in its `~/.local/bin`. The steward's account has no such link (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/nobuild.yml:50`), so `mix gatehouse.hotfix.land` ran with the plain mix in a fresh worktree that holds no dependencies. Every lane of a product then waits for a landing by hand.

## What Changes

- **`deployment/FR-12306`**: the account of the steward finds the mix of the loop host first on its PATH, as each loop account does.

## Non-Goals

- What the mix of the loop host does with a landing (`coding-loop/FR-12438`).
- The pass itself keeps starting on its prebuilt tree with the plain mix.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12306`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml`.

## Consumers

- Every product whose lanes the steward lands on a loop host with a check host.
  Cost: a landing asks a check seat for its compile, and is offered again on a later pass while every seat is busy.
  Escape hatch: a loop host with no check host keeps the plain mix.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Finished RESHER lanes the steward landed by itself | 0 of 1 offered | every lane that merges and compiles |
