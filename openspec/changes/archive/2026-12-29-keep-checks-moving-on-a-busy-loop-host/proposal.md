## Why

On 2026-12-09 an Axonn prepush on the loop host 217 (`loop@217.194.148.240`,
16 cores) held the whole heavy seat for more than four hours. Its progress
line (`~/orch-scratch/axonn-pp-tails.log` on 217) read `running: none … held by load 34.72 over ceiling 24` for over
6000 s: the run was admitted, yet its lane pool started no further lane.

- `testing/FR-1420` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2477`, `room/3`) holds a further lane while the five-minute load is at or
  above the seat's ceiling, and nothing bounds that hold. The load came from
  outside the run (coding-loop turns, trains, lane-gate precommits, sandbox
  VMs), so the run could not lower it by waiting. The whole seat stayed
  taken while it did no work, and every queued heavy run waited behind it.
- `heavy.slice` and `prepush.slice` carry `CPUWeight=50` against
  `app.slice`'s 100 (commit 0f95ef0712), while `deployment/FR-294` still
  says 1000. Under contention an admitted check gets half a coder's share.
- 33 of 56 BEAM VMs of the loop account (the loop services, their run and
  land units, the heavy runs, the lane gate) ran without `+sbwt none`. The
  host showed 23 % system time and about 300 000 context switches a second
  at a load of 37 to 46: idle schedulers spinning on a contested CPU.

## What Changes

- The lane pool's load hold gets a bound: a further lane held by the load
  for `load_hold` (300 s) starts anyway, one lane per bound, and the run
  prints why (`testing/FR-2076`).
- `heavy.slice` and `prepush.slice` weigh 100, as `app.slice` does: an
  admitted check and a coder share a contested CPU evenly. `deployment/FR-294`
  says so.
- The loop_host role writes `ERL_AFLAGS=+sbwt none +sbwtdcpu none +sbwtdio
  none` into each loop account's user environment, so every VM a user unit
  starts runs with busy-wait off (`deployment/FR-2306`).

Skipped: a hold that a running heavy run publishes to the loops (their bound
already halves for an aged run, `coding-loop/FR-605`); reaping a heavy-port
holder whose ticket ended.

## Impact

`packages/gatehouse/lib/gatehouse/tests/lanes.ex` (`slot_pool/1`), the
loop_host role's `slices.yml` and slice templates, their tests.
