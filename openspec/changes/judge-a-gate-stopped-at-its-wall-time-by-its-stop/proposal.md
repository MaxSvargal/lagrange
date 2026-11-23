## Why

On 2026-11-23 the gate of RESHER loop 6518486f (change 11, task 10.2, run
e33e8502) ran `mix precommit` on seat 1 of check-178. The route predicted
219 s from the seat's history; the run printed its test result after 3424.9 s
(`Result: 4688/4754 passed`, `Failed: 1 property, 65 tests`) and the lane gate
stopped it at its wall time of 3600 s (exit 124). The lines printed while the
VM stopped were `ExUnit.Server` ETS errors in `setup_all`. The loop parked the
run as "the gate failed and named no step, a harness fault (harness)" with
those lines as its tail, and the orchestrator answered "retry unchanged".

The code that does this:

- `packages/lagrange_loop/lib/lagrange/loop/gate.ex:329` (`parse/2`) and
  `packages/lagrange_loop/lib/lagrange/loop/gate.ex:386` (`unnamed/1`): an
  output with no step line and no gatehouse summary line ends
  `environment: :harness`, whatever its exit status; exit 124 has no case in
  `packages/lagrange_loop/lib/lagrange/loop/gate.ex:428` (`environment/4`).
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2225` (`machine/2`)
  writes the harness ask from the output's last lines, so the ask showed the
  shutdown noise and not the stop line or the 65 failed tests.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:500`
  prints `lane-gate: seat N of REPO ran over its wall time of S s; stopped`
  and exits 124.
- `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:268` (`duration/3`)
  takes the median of green rows only, so a run stopped at its wall time never
  enters the history and the next route predicts 219 s again.

Searched first (grep `wall time`, `exit 124`, `harness`, `named no step` over
`openspec/changes` and `openspec/specs` on main and every `origin/draft/*`):

- `retry-a-run-parked-on-a-machine-fault` (approved) `coding-loop/FR-796`
  turns a seat output with no result line into one local rerun. For a wall
  time stop that rerun repeats the same hour; its `coding-loop/FR-793` retry
  does the same. This change gives the stop its own kind ahead of both, and
  modifies neither.
- `bound-every-gate-wait-and-say-why` (approved) sets the walls
  (`deployment/FR-513`); it does not say how the loop reads a stop.
- The other two faults seen in the same loop are covered: a slot switched to
  another loop mid-turn (run edcc6d7e) by `coding-loop/FR-746` of
  `prune-and-rebuild-stale-loop-slots` (approved), and a slot with no deps
  (run efdc677d) by `coding-loop/FR-746`, `coding-loop/FR-796/S2` and the
  draft `admit-only-ready-worktrees` (`coding-loop/FR-691`).

## What Changes

- **A gate stopped at its wall time is judged by its stop**
  (`coding-loop/FR-803`). An output that carries the lane gate's wall time
  line, or a check that exits 124, ends `environment: :wall_time`, not
  `:harness` and not `:seat_output`. Its findings are the failed tests of the
  last test result line printed before the stop; the lines printed after
  that result line are dropped from the tail. The run is not rerun unchanged:
  it parks with kind `wall_time` and an ask that names the wall, the test time
  printed, the route's prediction and the failed test count.
- **A run stopped at its wall time enters the seat's history**
  (`testing/FR-1515`). `Seat.duration/3` counts a row with exit 124 at its
  wall seconds, so the next prediction for that kind on that seat is no lower
  than the stop it saw.

## Non-Goals

- Changing a wall time, the test selection of a product's `precommit`, or the
  route's choice of seat.
- The 65 failed tests themselves: they are RESHER's, judged in RESHER.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-803`, the wall time kind.
- `testing`: `testing/FR-1515`, a stopped run in the seat history.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
  `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex` and their tests.
