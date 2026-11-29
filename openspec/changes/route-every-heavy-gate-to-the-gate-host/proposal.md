## Why

The owner asked on 2026-11-24 to take load off the loop host 130.17.17.61 and
move it to the check host 178.172.172.255 wherever 178 has room. In the 24 h to
2026-11-24 05:42 UTC the loop ran 217 gate runs; 99 of them ran on 130, for
327,389 s of wall time, against 118 on 178 for 130,573 s (design.md,
`## Evidence`). Three paths keep heavy gates on 130, and a fourth hides why:

- **The host prepush helper never asks a remote seat.** A main or branch
  prepush unit is `lagrange-prepush` under `lagrange-green`. With
  `PREPUSH_QUEUE` empty, as on 130 (`lagrange_loop_prepush_queue: ""`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:129`),
  the unit runs `mix gatehouse.run prepush` in its clone
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:492-495`),
  which waits for a local heavy seat and never routes. With a queue set, the
  ticket it enqueues runs the helper itself
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:382`),
  so its kind is the helper's command
  (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:175-188`), which
  `Gatehouse.HeavyRun.Remote.gate/1` does not know
  (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:129-133`), and the
  queue's router skips it (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:934-948`).
  No setting changes this. The Lagrange main prepush `91b86aa6` held the only
  host heavy seat of 130 for 180 min, ended at its bound with exit 124 at load
  up to 160 on 16 cores, and nine tests "passed alone 3 times, failed under
  load". The landing prepush of a RESHER loop waited behind it for 60 min and
  ended `environment` (exit 75).
- **A consumer's loop runs the platform it pins.** RESHER pins Lagrange
  `6c7f0bad` (`resher@e9ea2753ae24:mix.exs:149`). There `Lagrange.Loop.Gate`
  routes a precommit only and has no `Lagrange.Loop.Ready`; the prepush
  routing of `coding-loop/FR-729` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:185-189`,
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:834`,
  `packages/lagrange_loop/lib/lagrange/loop/staging.ex:346`) and the ready
  check of `coding-loop/FR-691` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:119-127`)
  are on Lagrange main since `a654218c0`. So every RESHER landing prepush
  (4 of 4 in 24 h, 17,443 s, none green) took no route line and ran on 130.
  The pin bump is a person's or the pin-raise loop's step, not this change.
- **A refusal the asking host made is read as the seat's.** The route runs
  `mix gatehouse.remote GATE --seat NAME` in the worktree
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:253-266`) and reads any
  exit without the seat line as "check-178 refused the run". Of 45 RESHER
  precommit fallbacks in 24 h, 24 never reached 178: the worktree answered
  `The task "gatehouse.remote" could not be found` (62,234 s run on 130), and
  2 more `lock mismatch: the dependency is out of date` of dep `lagrange`.
  Nothing retries them once the worktree is made ready.
- **The place and the reason are text in a log only.** The `gate_run` event
  holds no seat, place or fallback reason
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2830-2854`); the numbers
  above had to be read back by grepping 217 logs.

This change extends, and does not edit, `route-heavy-runs-to-the-seat-that-finishes-first`
(`testing/FR-1347`), `route-light-reruns-and-loop-prepushes-by-their-weight`
(`coding-loop/FR-729`), `admit-only-ready-worktrees` (`coding-loop/FR-691`)
and `stop-the-route-fallbacks-a-ready-seat-does-not-need` (`coding-loop/FR-770`
to `FR-773`), all approved.

## What Changes

- **`deployment/FR-580`: the host prepush helper asks the gate host first.**
  Before it takes a local heavy seat, `lagrange-prepush` enqueues its run as a
  `prepush` ticket that names the branch, the commit and the mirror, so the
  heavy queue's router can send it to a remote seat. A routed run's exit, log
  and verdict row are written to the helper's own files, the seat named, so
  `lagrange-green` and `--wait` read it as a local run. A run the router keeps
  here, or a seat refuses, runs here with the reason as the log's first line.
- **`testing/FR-1524`: the heavy queue routes a ticket by its commit.** A
  ticket that names `sha` and `repo` is packed from that repository at that
  commit, not from a working tree, and a commit the seat's mirror already
  holds is sent by name (the rule of `coding-loop/FR-770`).
- **`coding-loop/FR-824`: a loop gate records where it ran and why.** The
  `gate_run` event gains `route: {place, seat, reason}`. A remote call that
  fails before the seat's line is a local refusal, named `not ready here`,
  not the seat's; the worktree is made ready once (`coding-loop/FR-691`, then
  `mix compile` of the dependencies) and the remote call is tried once more
  before the gate runs here.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| Which seat finishes first; ties; the seat report | `testing/FR-1347`, `coding-loop/FR-723` |
| A loop prepush routes only with `route: true` | `coding-loop/FR-729` |
| A worktree is ready before it takes a seat | `coding-loop/FR-691` |
| Empty bundle, stale seat clone, borrowed estimate, self seat | `coding-loop/FR-770` to `FR-773` |
| One seat for every gate run | `admit-every-gate-run-through-one-seat` (approved, 0 of 8) |

## Non-Goals

- Bumping RESHER's Lagrange pin. The orchestrator or the pin-raise loop
  (`raise-a-consumers-pin-after-a-green-platform-main`) moves
  `resher@e9ea2753ae24:mix.exs:149` and its lock to `a654218c0` or later.
- Changing the lane gate's admission floor on 178 or its seat count.
- Routing a light step, a coding session or a converge.
- Editing any approved change named above.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: FR-580 is added.
- `testing`: FR-1524 is added.
- `coding-loop`: FR-824 is added.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`:
  the enqueue names `--kind prepush`, the sha and the mirror; a `--routed`
  entry writes the files of a routed run.
- `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex`,
  `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`,
  `packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex`: `--kind`, packing by
  commit, the routed run's end hook.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the local refusal, the
  one retry, the `route` map in the `gate_run` event.
- Tests: `packages/lagrange_host/test/loop_host_prepush_route_test.exs` (new),
  `packages/gatehouse/test/gatehouse/heavy_queue_test.exs`,
  `packages/lagrange_loop/test/lagrange/loop/gate_route_test.exs`.

## Consumers

- RESHER and Lagrange loops on 130.17.17.61 get the `route` map and the local
  refusal once their pin holds this change. The host prepush units of both
  products route once the loop host is converged with it. Escape hatch:
  `GATEHOUSE_LOCAL_ONLY=1` keeps every run here, as today.

## Metric

| Item | Baseline (MEASURED 2026-11-24) | Target |
|---|---|---|
| Loop gate wall time run on 130 in 24 h | 327,389 s of 457,962 s (71%) | at most 30% while 178 is under its floor |
| Host prepush units that asked 178 | 0 | every unit |
| Fallbacks that never reached the seat | 26 of 53 | 0 after one retry, else named `not ready here` |
| `gate_run` events with a place and reason | 0 of 217 | all |
