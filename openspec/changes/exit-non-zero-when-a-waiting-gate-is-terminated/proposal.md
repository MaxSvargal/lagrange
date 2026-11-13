## Why

MEASURED 2026-11-14 at 02:31 on the owner's Mac: a `mix gatehouse.run` that
was waiting for the gate seat received SIGTERM and exited 0 without running
any step. The BEAM turns SIGTERM into a clean `init:stop`, whose status is 0.
A caller (a lane, a hook, `lagrange-prepush`, the orchestrator) reads 0 as a
green gate, so a run that never ran passes.

## What Changes

- **A terminated gate exits non-zero** (`testing/FR-1278`). `mix gatehouse.run`
  and the other gate entries handle SIGTERM, release the seat or leave the
  queue, print `terminated while waiting for the seat` or `terminated while
  running STEP`, and exit 143.

## Non-Goals

- Killing process groups of a cancelled run: `reap-a-cancelled-runs-process-group`.
- SIGKILL, which no process can handle; the seat frees by the kernel as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1278`.

## Consumers

- Lagrange: `Mix.Tasks.Gatehouse.Run` and the gate entry points.
- Axonn, Reelsberry, RESHER: no edit.

Cost: none for a consumer.
Escape hatch: none needed; a caller that read 0 as green now reads 143.

## Impact

`packages/gatehouse`: `Mix.Tasks.Gatehouse.Run`, `Gatehouse.HeavyRun`.

## Metric

Gate runs that ended by SIGTERM with exit status 0, from the catch ledger:
target 0, from at least 1 on 2026-11-14.
