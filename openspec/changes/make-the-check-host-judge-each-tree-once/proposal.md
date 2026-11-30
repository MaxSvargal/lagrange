## Why

On 2026-11-29 at 08:44Z five hotfix proves of main (lgcodeindex, lgtaskpack, lgdrafts4, lgacctany, lgmemport, main 4c48c58f) ended HOTFIX-UNPROVEN (`~/orch/trainq/events.log:3299` to `:3303`). The check host refused each prepush three times, 300 s apart: "heavy gates hold 9 of 10 lane-gate seats of lagrange, one stays for light runs". All nine holders were lane `step:affected` runs and two prepushes of mains that had already moved on. The refusal is in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1162`. `--wait` lifts only the load ceiling, not the seat rule, so a main prove has no way past lane runs.

A 48 h measurement of the check host (64 cores, all gate units 1237 core-h, about 25.8 cores on average, peaks at load 214) puts the largest avoidable cost elsewhere. 27 resher precommits ran into their 3600 s wall and ended with no verdict (about 5690 core-min/day). 13 of the 14 readable ones were still rerunning failed tests alone when the wall stopped them. The reruns in `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1156` have no time bound. Next come trees judged twice by the same gate (at least 9 of 420 runs with a known tree, about 800 core-min/day scaled) and full resher recompiles in a seat whose `_build` holds another base (37% of resher runs, about 770 core-min/day).

## What Changes

- **`deployment/FR-1678`: a main prove waits for a seat and goes first.** A main prove is an attached prepush of the tip of the mirror's default branch. It is never refused for seats: it waits with no bound and takes the next free seat. While it waits, every other claim is refused. Once that branch moves on, the prove ends superseded with exit 75, whether it is still waiting or already running. Only the newest main is proved.
- **`deployment/FR-1679`: no alone rerun starts once the rerun time is up.** The lane gate gives a run with a wall time `GATEHOUSE_RERUNS_UNTIL`: the deadline less a sixth of the wall time. After that time, a failed test is not rerun alone and its lane stays failed. A red run then ends red with its findings, not at the wall with none.
- **`deployment/FR-1680`: a green verdict answers the same tree, gate and main.** The log of a green run is kept, keyed by its tree, its gate and the main tip it started on. A later claim with the same three is answered from that log, with no run. A red run keeps nothing. Records older than a day are removed.
- **`deployment/FR-1681`: a claim takes a warm seat first.** Among the free seats, a claim first takes one whose clone sits on the bundle's base, so the run compiles only the diff.

## Non-Goals

- Changing the alone rerun count of `testing/FR-1006`: the reruns stop at a time, not after fewer tries.
- Dropping recorded passes from every diff selection: `testing/FR-1375/S1` keeps the whole suite when the base is missing. A product that wants it passes `--unpassed` (`testing/FR-1532`).
- The queue's train speculation (`~/orch/trainq.sh`), which is outside this repository.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1678` to `deployment/FR-1681`.

## Metric

- `check_host_core_minutes_per_day`: the CPU of all gate units on the check host per day, from the user journal's "Consumed X CPU time" lines. 2026-11-27 to 2026-11-29: about 37100. Target: 7000 lower once the lane gate is converged.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (main prove, verdict records, seat choice, the rerun time) and `packages/lagrange_host/test/loop_host_lane_gate_test.exs`.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex` (`reruns_until/1`) and `packages/gatehouse/test/gatehouse/tests/lanes_alone_test.exs`.

## Consumers

- The lane gate: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` claims seats and sets the rerun time.
- The test lanes of every product's gate: `packages/gatehouse/lib/gatehouse/tests/lanes.ex` stops alone reruns at the time.
- The orchestrator's queue, whose hotfix prove calls `lagrange-lane-gate REPO prepush --wait --commit=SHA` and reads the superseded exit.

Cost: about 4 tasks in `lagrange_host` and `gatehouse`, one converge of the check host.
Escape hatch: revert the lane-gate script to its previous commit and converge; `GATEHOUSE_RERUNS_UNTIL` unset turns the rerun time off.
