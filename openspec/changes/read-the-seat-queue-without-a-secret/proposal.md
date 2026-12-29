## Why

`lagrange-lane-gate` reads its settings before every command (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:496`) and refuses for an account without them, and `status` takes a run id. On 2026-12-29 nobody but the owner of the seats of 178 could say who held them, who waited, for how long, or whether memory, load, pressure or a promise to an admitted run refused the next one.

## What Changes

- **`deployment/FR-12271`: `lagrange-lane-gate REPO queue [--json]`.** It lists each held seat and each waiting run with its gate, class, tree, age and the refusal of its last look. It needs no settings of its own, no sudo and no secret, and changes nothing.
- **`coding-loop/FR-12421`: `mix lagrange.loop checkin` shows the same rows** for the repository of each mirror of the host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-12271` (added).
- `coding-loop`: `coding-loop/FR-12421` (added).

## Non-Goals

- The seats of another host: run the command there.
- The local wait of `mix gatehouse.heavy`, which has its own `heavy status`.
- Any change to who is admitted or in what order.

## Metric

`commands_that_name_why_a_seat_run_waits`, baseline 0, target 1 for an account that owns no seats. Falsified if a waiting run on 178 shows `not recorded` a minute after it was queued.

## Impact

- `packages/lagrange_host`: `lagrange-lane-gate`.
- `packages/lagrange_loop`: `Lagrange.Loop.Checkin`, `Lagrange.Loop.CheckinSources`.
