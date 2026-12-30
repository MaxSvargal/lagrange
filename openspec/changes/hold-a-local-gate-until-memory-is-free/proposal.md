## Why

On 2026-12-30 the check host 178 reached a memory pressure of 20 percent (full, avg300) with 7 GB available. Its largest holder was one loop whose `mix gatehouse.run precommit` found every seat busy and ran in the warm checkout of the host itself: five to seven test VMs of 1.7 GB each, 10 to 12 GB for 86 minutes. The seats had refused that run for lack of memory. The mix of the host (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:127`) then started it on the same host at the 8 GB floor that every small command has, outside the memory admission of the seats.

## What Changes

- **`deployment/FR-12303`**: `mix precommit` and `mix gatehouse.run` start on the host itself only while the host has the memory a whole gate needs. Every other command keeps the present floor.

## Non-Goals

- The memory admission of the seats and the 8 GB floor of the small commands stay.
- The number of test VMs one gate starts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12303`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`, `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-mix.env.j2` and `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`.

## Consumers

- Every product whose loop host falls back to a local run when its check seats are busy.
  Cost: a precommit waits for a seat, or for memory, where it started at once at 8 GB.
  Escape hatch: `lagrange_loop_mix_gate_floor_mb: 0` in the inventory keeps the one floor for every command.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Memory pressure full avg300 of the check host while a local gate runs | 20 % | under 5 % |
| Memory available when a local gate starts | 8 GB | 16 GB |
