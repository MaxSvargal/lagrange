## Why

On 2026-11-26 the `gettext` step of the 178 lane gate was red with Spark's `required :repo option not found` on every
run that seat 2 of `lagrange` took, and green on seats 1, 3 and 4 on the same trees: seat 2 red 8 of 8, the others green
7 of 7 (design.md, `## Evidence` 1). main's code was not at fault. The suspect is a broken dependency build that seat 2
kept in its own package builds, `/home/gate/lane-gate/lagrange-2/packages/*/_build`: the lane gate cleans a seat with
`git clean -fdxq -e deps -e _build` before a run
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1061`) and after it
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:725`), so a bad build stays there. Each
seat has its own pass keys for the step (`ops/lib/gates/runs.ex:231`), so seat 2 never recorded a pass and stayed red.

Nothing in the gate saw that one seat disagreed with the others. For about a day every lane that touched
`packages/gatehouse/lib` or `.gatehouse.exs` (which make the step extract every package) was held as if main were red:
msgcheck-1126, supersede-1126, onetrainscr-1126 and rehmerge-1126 (evidence 2). The red seat stayed in service from the
first red at about 03:47Z to the last at 11:33Z, then the orchestrator cleared seat 2's package test builds by hand under
its seat lock. That clearing was a one-time bridge. This change makes the gate do it.

## What Changes

- **`deployment/FR-2028`: the lane gate records each run per seat and finds a diverged seat.** Each run that ends appends
  one row to REPO's seat log, `lane-gate-REPO-seats.log` beside the seat locks: time, seat, gate, tree, exit and the
  failed steps the gate's verdict line names. A seat is suspect when a step it ran red on a tree passed on another seat
  for the same tree in the log, or when its run log shows a compile error raised by a dependency's option check (by
  default Spark's `required :NAME option not found`, a pattern the seat settings can widen).
- **`deployment/FR-1933`: a suspect seat is quarantined, healed under its own lock and the run is rerun once elsewhere.**
  The entry keeps the suspect seat's lock, marks the seat quarantined so no claim takes it, and removes the seat clone's
  `packages/*/_build/test` and root `_build/test`, never `deps` or another seat's files. It reruns the same bundle once
  on another free seat (no second rerun) and exits with that run's status. Its verdict names both seats:
  `lane-gate: seat N of REPO diverged on STEP; healed; rerun on seat M`. The quarantine ends when the removal ends.
- **`deployment/FR-1934`: the gate reports seat health.** `lagrange-lane-gate REPO seat-health` prints, from the seat
  log, the divergence events per seat in the last 7 days and, for each, the minutes from that seat's first diverged red
  to its heal.

## Non-Goals

- Seeding a seat's root build from a warm build of main: `seed-each-lane-gate-seat-from-a-warm-build-of-main`
  (`deployment/FR-1523`). That seeds the root `_build/test` only and does not look at `packages/*/_build`.
- Marking dependents stale when the lock moves: `rebuild-a-package-builds-dependents-when-the-lock-moves`
  (`testing/FR-1547`). Here the lock did not move; every seat had the same versions.
- Finding which dependency beam was broken on seat 2. The heal removes the test builds whole.
- Retrying a red that every seat shares. A red on all seats is a real finding and is never rerun.
- The `gettext` step itself and the extract's `--force-elixir` call (evidence 4).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2028`, `deployment/FR-1933` and `deployment/FR-1934`.

## Metric

- Seat divergence events per week, from `lagrange-lane-gate lagrange seat-health` on 178 (was at least 8 runs on one seat
  on 2026-11-26, none of them reported).
- Minutes a red seat stayed in service: at most the length of one run plus its heal (was about 466 minutes on
  2026-11-26, 03:47Z to 11:33Z, ended by hand).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: the seat log row at the entry's end,
  the suspect check, the quarantine mark read by the claim, the heal and the one rerun, and the `seat-health` verb.
- `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` (new, `:local_play`, as
  `packages/lagrange_host/test/loop_host_lane_gate_test.exs` runs the entry over stub seats).
- Package `lagrange_host`. No app, resource or Elixir module changes.
