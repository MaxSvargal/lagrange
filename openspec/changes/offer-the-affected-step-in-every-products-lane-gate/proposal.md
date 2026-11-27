## Why

RESHER briefs of 2026-11-27 asked for `lagrange-lane-gate resher precommit-step:affected`. The RESHER gate answered "no step
affected; the steps are readonly, test_integrity, precommit, dead_paths, prepush" (lane brief of gapdrafts-1127). The lane
gate runs `precommit-step:NAME` as `mix gatehouse.step NAME --all`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1099`), so it can only run a step the product's
`.gatehouse.exs` declares. Lagrange declares an `affected` step, RESHER keeps its affected run inside the `precommit` alias
(`gatehouse.affected --since-base`), so for RESHER there is no such step. The usage line names the gate kinds but no step
names (`lagrange-lane-gate:94`), and the refusal for an unknown gate names only the four kinds (line 130). An agent learns
the step names by failing a run on the seat.

## What Changes

- **`testing/FR-1590`: the lane gate offers `precommit-step:affected` for every product repository.** When the product
  declares no step named `affected`, the gate runs `mix gatehouse.affected --since-base` for that name, the same selection
  the product's own precommit alias ends in. A declared step of that name wins.
- The refusal of an unknown step prints the step names the product declares and `affected`; the usage line says
  `precommit-step:NAME` takes a step of the product's gates and names `affected` as always available.

## Non-Goals

- Adding an `affected` step to RESHER's `.gatehouse.exs` (a person patch in RESHER).
- The selection rules of `gatehouse.affected` (see `openspec/changes/archive/2026-11-19-select-affected-tests-from-the-fork-of-the-base` and `testing/FR-1375`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1590` (added); it extends `testing/FR-1476` (a precommit's step rerun alone).

## Metric

- Briefs that name `precommit-step:affected` and are refused by a product gate: 2 of 2 RESHER briefs in lane rs11h-1127 and the brief of this lane. Target 0.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (usage, gate case, run line) and `packages/lagrange_host/test/loop_host_lane_gate_*` tests.
