## Why

`GATEHOUSE_KEEP_GOING=1` starts every test lane after one fails
(`packages/gatehouse/lib/gatehouse/fail_fast.ex:25`), so one prepush shows every red
of a tree. A run sent to a seat with `mix gatehouse.remote prepush` loses it: the
remote run passes only the gate and `--hotfix`
(`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:575`), ssh carries no
environment, and the seat's `lagrange-lane-gate` accepts no such flag
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:266`).
The seat's prepush then stops at the first red lane.

MEASURED 2026-12-04 on 217: the prepush of `orch/integrate-1203` (tree of
`85aa0828ab`), run with `GATEHOUSE_KEEP_GOING=1 mix gatehouse.remote prepush`, failed
in `gatehouse-r0+1` and left 45 items not started. Finding the other reds took a
local run of every package suite, about an hour of wall time on a laptop, while the
32-core seat sat idle.

## What Changes

- **`testing/FR-1752`: a remote gate keeps going when asked.** With
  `GATEHOUSE_KEEP_GOING=1` set, `mix gatehouse.remote` (attached, `--detach` and
  `--wait`) sends `--keep-going` with the gate, and `lagrange-lane-gate` runs that
  gate with `GATEHOUSE_KEEP_GOING=1`. Without it nothing changes.

## Out of scope

- Other knobs of `Gatehouse.Config`: each one a seat honours gets its own flag when a
  measured need names it.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`,
  `packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex`, the role file
  `lagrange-lane-gate`, and their tests.
- Operator: an integration prepush on a seat reports every red in one run.
