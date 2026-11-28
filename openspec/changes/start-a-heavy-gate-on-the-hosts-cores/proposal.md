## Why

MEASURED 2026-11-21 on dev1 (16 cores, `GATEHOUSE_HOST_HEAVY_RUNS=1`): the
Lagrange watch (`lagrange-loop-lagrange.service`) ran the steward's staging
`mix prepush` in `~/loops/lagrange.loop/staging` with `GATEHOUSE_SEATS=12`
and `ERL_AFLAGS="+S 2:2 +sbwt none ..."`, the share of one coder turn. The
prepush held the host's one heavy seat for more than 3 hours at about 25%
CPU of the 16 cores, and two other prepushes queued behind it. Its test
lanes started with `+S 2:2` too.

The code that does this:

- `packages/lagrange_loop/lib/lagrange/loop/gate.ex:103`: every gate check
  gets `VmSchedulers.env/1`, whatever the gate.
- `packages/lagrange_loop/lib/lagrange/loop/vm_schedulers.ex:28`: its seats
  are the machine's limit of turns at once (`Limits.limit/0`, 12 on dev1),
  and `vm_schedulers.ex:32` turns 16 schedulers over 12 seats into `+S 2:2`.
- `packages/lagrange_loop/lib/lagrange/loop/staging.ex:343`: the staging
  grade is such a check, of `prepush`.
- `packages/gatehouse/lib/gatehouse/budget/schedulers.ex:100` and
  `packages/gatehouse/lib/gatehouse/budget.ex:170`: inside the prepush, a
  `+S` the VM started with counts as the operator's (`testing/FR-1284`), so
  every test lane keeps `+S 2:2` instead of its own share.

A prepush is a heavy run (`packages/gatehouse/lib/gatehouse/gates.ex:952`,
`testing/FR-935`). Under `GATEHOUSE_HOST_HEAVY_RUNS` it holds one of that
many seats of the whole host (`testing/FR-1231`), so while it runs the
host's cores are its to share with the other heavy runs, not with the
coder turns.

## What Changes

- **A heavy gate check on a host that bounds heavy runs starts on the
  host's cores** (`coding-loop/FR-419`, modified, scenario S3): the loop
  starts it with `GATEHOUSE_SEATS` set to the host's bound and with the
  busy-wait flags and no `+S` in `ERL_AFLAGS`. The prepush VM then runs on
  every core, and `testing/FR-1284` gives each of its test lanes the cores
  over the heavy runs and the lanes' units. Light checks and coder turns
  keep the turns' share. A value the loop's own environment sets is kept.

## Non-Goals

- How many heavy seats a host has, or which gates are heavy.
- The share of a heavy run on a machine with no host bound.
- The `loop_host` role's environment (`set-the-vm-scheduler-flags-through-the-host-role`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: modifies `coding-loop/FR-419` (adds S3).

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`):
  - `Lagrange.Loop.VmSchedulers`: `env/1` takes `:heavy`
  - `Lagrange.Loop.Gate`: `check/4` marks a `prepush` heavy
- No resource change.

## Metric

- CPU of a staging prepush holding dev1's heavy seat: about 25% of 16 cores
  on 2026-11-21; target over 60% while its test lanes run.
