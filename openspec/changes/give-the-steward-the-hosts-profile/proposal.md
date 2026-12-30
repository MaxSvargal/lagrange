## Why

The steward lands the finished work of lanes only from the directory its host profile names as `lane_reports` (`packages/lagrange_loop/lib/lagrange/loop/steward.ex:364`). The role writes that profile into the home of the loops' owner, and the steward's account has a home of its own and an environment that names no profile (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/steward.env.j2`). So the steward reads the defaults, which name no reports, and lands nothing. On 2026-12-30 five working lanes held 36 ticked tasks and no pass offered one.

## What Changes

- **`deployment/FR-12275`**: the steward's environment names the host profile of the loops' owner.

## Non-Goals

- A profile of the steward's own: the host has one, and the steward acts for its loops.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12275`.

## Impact

- `lagrange_host`, `packages/lagrange_host/priv/ansible/roles/loop_host/templates/steward.env.j2`: one line.
- `packages/lagrange_host/test/loop_host_steward_test.exs`: the scenario.

## Consumers

- The steward of every loop host. Without `lane_reports` in the owner's row its pass does what it did.
  Escape hatch: `lagrange_steward_env` with a `LAGRANGE_LOOP_HOST` of its own, which the environment lists last.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Ticked tasks held by working lanes for more than two steward passes | 36 in five lanes | 0 |
