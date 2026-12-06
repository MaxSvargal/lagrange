## Why

The owner, 2026-12-06: "build a green base as fast as possible, the loops must
move and the checks must not hold up development".

The nightly whole proof of Lagrange main on host 178 (account gate) ended
without a verdict and still marked main red. `lagrange-green-full.service`
started at 21:08 +03; the routed prepush of 93e4b96c, heavy ticket
`1796582834897742-3325`, was admitted at 21:49:55 and ended at 22:21:04 with
exit 124. Its ticket reads `"ended_by":"hang"`, `"quiet_ms":1806622`,
`"timeout_ms":null`: the heavy queue's hang watch (`testing/FR-1356`) stopped
it, no test failed, no step ran. `lagrange-green` read the 124 as a failed
proof and wrote `93e4b96c...<TAB>prepush 93e4b96c failed with 124` to both
`/srv/git/lagrange.git/lagrange-green-failed` and `lagrange-green-full`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:88-89`
at 152b076cc). The marker makes every loop read main as red
(`packages/lagrange_loop/lib/lagrange/loop/status.ex:227`), green stays,
and `lagrange-green-full` naming the tip keeps the filler and the next run
from proving that tip again (`lagrange-green:50`,
`lagrange-filler:108`). See design.md, Evidence.

## What Changes

- **`deployment/FR-2212`: a whole proof that ends with 124 is no verdict.**
  `lagrange-green` prints `deadline, not a verdict`, writes neither
  `lagrange-green-failed` nor `lagrange-green-full`, and exits 75, so main
  is not marked red and the tip is proved again.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: deployment/FR-2212 (added).

## Non-Goals

- No new deadline on a proof. The measured run had none
  (`"timeout_ms":null`); the hard ceilings stay as they are: the hang watch
  (`testing/FR-1356`, 30 min), the holder bound (`testing/FR-1416`, 180 min)
  and a routed seat's `LANE_GATE_MAX_S_HEAVY` (14400 s on 178).
- The 3600 s wall of a lane-gate precommit (`LANE_GATE_MAX_S_PRECOMMIT`) that
  ended a RESHER lane gate the same day: a lane gate, not a proof of main.
- Why the admitted run sat silent for 30 minutes before its unit started.

## Metric

- Red markers on main written by a proof that ended with 124: 1 on
  2026-12-06 on 178; target 0.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green`:
  the 124 branch.
- `packages/lagrange_host/test/loop_host_green_deadline_test.exs`: the tests
  of report-a-whole-proof-cut-short-as-no-verdict.
