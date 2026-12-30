## Why

The steward of a loop host runs from its own checkout of the platform (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:26`). Only the play of a converge moves that checkout, and since `deployment/FR-12260` a landing that changes no role runs no play. So a landed fix of the steward's code reached the host only with the next change of a role. On 2026-12-30 the host recorded commit `dacc30564a` as converged at 00:45 MSK while the steward ran `4e8cb277d7`, and passed over three lanes whose ticked tasks the new code lands.

## What Changes

- **`deployment/FR-12260`**: a landing that changes no role runs the kept play for the tasks of the steward's checkout alone.

## Non-Goals

- What the watches run: they follow the loops' own checkout.
- The build a steward pass uses: `run-each-steward-pass-on-a-prebuilt-tree`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: MODIFIED `deployment/FR-12260`.

## Impact

- `lagrange_host`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge`: the tags of the play follow what differs.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml` and `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml`: the tag `steward_checkout`.
- `packages/lagrange_host/test/loop_host_self_converge_test.exs`: the changed scenario.

## Consumers

- Every loop host that converges itself.
  Cost: one short play and one compile per landing.
  Escape hatch: `lagrange_loop_self_converge` empty.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Landings the steward's checkout is behind the converged commit | 2 | 0 |
