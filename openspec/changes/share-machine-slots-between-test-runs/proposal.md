## Why

A focused precommit can spend its entire time waiting for a test port.
On 2026-12-17 a RESHER precommit reported its first lane running for over
19 minutes without starting a test process. The planning estimate covered
test work and boot, excluding contention with other worktrees. See the
machine-slot entry in `packages/gatehouse/lib/gatehouse/heavy_run.ex:334`.

## What Changes

- Reuse the seat wait list for contended machine ports.
- Allow a waiting lane to use capacity that returned after planning.
- Distinguish waiting for a machine port from running a test.
- Share equivalent frozen snapshots and suppress duplicate pending loop jobs.
- Tighten admission for lanes with a higher measured memory cost.
- Let an agent submit a local precommit and collect that exact result after independent work.

## Capabilities

### Modified Capabilities

- `testing` adds admission and reporting rules for test lanes shared by runners.

## Impact

`gatehouse` orchestrates admission and snapshots, `gatehouse_seat` reads
live waiters, and `lagrange_loop` reuses a pending task job. No new service, operator setting,
gate step or acceptance condition. Consumers pick up the change with their
next platform pin. An older runner still competes by polling.
