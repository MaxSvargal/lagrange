## Why

On 2026-11-27 the train queue classed train rstrain41 as a real red of its tree while 56 ExUnit timeouts and DBConnection
checkout errors hit 19 unrelated test files across all 8 shards of the same run, during a memory thrash of the check host:
memory pressure (PSI) `full avg60` at 48% on 178 at 14:01Z. Unrelated files failing together in every shard, with timeouts
and checkout errors and no assertion failure, is the signature of a host that cannot run its tests, not of a tree that fails
them. A real classing starts the culprit search (`coding-loop/FR-1586`), which spends hours bisecting a tree that is fine,
holds its entries and delays every lane behind them.

Two neighbours are already approved and do not cover this (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2434` prints the same `LANE FAILED (137)` for a ceiling halt and an OOM kill): `verification/FR-1585` (a VM ceiling halt is a red of the tree)
and `deployment/FR-1586` (admission by CPU pressure and free memory, before a run starts). Nothing reads the pressure at
the time a run fails.

## What Changes

- **`coding-loop/FR-1590`: a red whose failures are timeouts and checkout errors over many shards while memory pressure was high is classed `harness`, and the culprit search skips it.** The classing reads the run's failures (ExUnit timeout lines and `DBConnection` checkout errors, no assertion failures), counts the shards and test files they hit, and reads the seat's memory pressure over the run's last window from the host facts. A harness red is rerun once on a calm seat, never held, and recorded with its evidence; it does not start the culprit search.
- A VM-ceiling halt (status 137 with the ceiling line) keeps `verification/FR-1585`: a red of the tree, so a harness class never applies to it.

## Non-Goals

- Admission (`deployment/FR-1586`) and the ceiling report (`verification/FR-1584`).
- Fixing the thrash itself.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1590` (added); it narrows the real-red classing that starts `coding-loop/FR-1586`.

## Metric

- Train reds classed real with timeouts and checkout errors as their only failures over 3 or more shards: 1 of 1 (rstrain41, 2026-11-27, 56 failures, 19 files, 8 shards). Target 0, each classed harness and rerun once.

## Impact

- The train queue's red classing (dev2's `~/orch/trainq`, outside the repository; its Lagrange side is `packages/lagrange_loop`, the verdict record and the host facts it reads) and the verdict's failure summary.
