## Why

The owner's rule of 2026-12-04 is that checks run asynchronously and nobody
waits on them (translated). `mix gatehouse.remote GATE --detach` is how an
orchestrator or a lane starts one. When the seat is held or the host is
loaded, the host's `lagrange-lane-gate` queues the run, prints
`lane-gate: run ID of REPO queued N` and exits 0
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
deployment/FR-533). `Gatehouse.HeavyRun.Remote.detach/5` only accepts a line
ending in `detached`, so the client says `refused the run (exit 0)` and exits 1
although the run is queued and runs later. On 2026-12-03 the orchestrator read
that as a refusal and started the same gate again.
The client matches only `{:detached, id}` (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:127`).

## What Changes

- **`testing/FR-1750`: a queued detach is a detached run.** A detach whose
  host answers exit 0 with `lane-gate: run ID of REPO queued N` gives
  `{:detached, ID}`. `mix gatehouse.remote` prints the id with its queue
  position and how to attach, and exits 0.

## Non-Goals

- Changing the host's queue or its order.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1750`.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`: `detached_id/1`
  reads the queued line too.
- `packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex`: the message names
  the queue position.
