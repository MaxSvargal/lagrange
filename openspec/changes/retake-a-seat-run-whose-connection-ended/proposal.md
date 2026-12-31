## Why

On 2026-12-31 a test run of 65 files on a check host was lost twice, about 40 minutes each: the seat took it, the ssh of `lagrange-mix` then ended with 255, and the caller read 255 as a red of its tree. The lane gate keeps such a run alive for `LANE_GATE_ORPHAN_S` (300 s, `deployment/FR-446`), but a mix run could not be joined: its key held the entry's process id (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`), and its result went with the seat's lock. The runs of an account also share one ssh connection (`ControlPath` of `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/fleet.yml`), so its end takes every one of them.

Two alarms of the loop hosts named no fault. The `skill:` row of `mix host.probe --loop` fails for a product that deleted its copy of the platform's skills, although the loop links the pinned copy into each slot (`coding-loop/FR-10459`). A hold with `hold_by: owner` is a metadata finding, so the watch opened one inbox item for each of 15 holds of a product.

## What Changes

- **`deployment/FR-12312`**: a run that lost its connection is joined again on its seat, or its kept result is fetched. A run that is gone starts again once, on the first host that takes it. After a second loss the caller gets 75, no verdict. Each run has an ssh connection of its own.
- **`deployment/FR-255`**: the `skill:` row also accepts the pinned platform's skill, which a coder session sees through the slot's link.
- **`verification/FR-1271`**: `hold_by: owner` reads as `person`, for every reader of a change's metadata.

## Non-Goals

- Two results for one run: a run writes in its seat only, and the caller applies the one result it got.
- The shared connection of the fleet's other ssh calls (`deployment/FR-480`).
- `mix lagrange.loop hold` goes on writing `person` or `orchestrator`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12312`.
- `loop-host`: MODIFIED `deployment/FR-255` with `S5`.
- `verification`: MODIFIED `verification/FR-1271` with `S4`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` and `packages/lagrange_host/priv/bin/probe-loop.sh`.
- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex`.

## Consumers

- Every product whose loop host sends its mix commands to a check host.
  Cost: a check host keeps the result of each mix run, with its builds, for ten minutes and until the next mix run of the repository ends. A run opens an ssh connection of its own, one handshake more.
  Escape hatch: `LAGRANGE_MIX_REJOIN_S=0` asks a host that does not answer only once before the run starts again.
- The operator converges the check hosts before the loop hosts. A check host from before this change refuses `--rejoin`, and the run starts again once.

## Metric

| Item | Baseline (MEASURED 2026-12-31) | Target |
|---|---|---|
| Runs lost to an ended connection and read as a red | 2 runs, about 80 min | 0 |
| Inbox items for `hold_by: owner` | 15 | 0 |
