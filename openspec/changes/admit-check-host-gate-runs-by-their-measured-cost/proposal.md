## Why

The check host 178 (32 cores) admits a lane gate run by one load sample at
its start: a heavy run waits when the five-minute load is at or over 1.5
times the cores
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:878`).
Runs admitted on a calm host then start together. During the RESHER gate
of `rswave4-1126` on 2026-11-26 the load rose from 4.6 to 51, the seat
wall of 3600 s stopped the run (`lane-gate: seat 4 of resher ran over its
wall time of 3600 s; stopped`, exit 124) while it was rerunning failed
tests alone, and the property tests that had hit their 180 s timeout
(line 70 of `rate_rules_property_test.exs`, line 139 of `accounting_policy_property_test.exs`,
line 35 of `storage_bin_property_test.exs` among them) passed alone in 24 and 39 s
on 130 (design.md, Evidence). The gatehouse also printed `machine slots:
... all 32 are held`
(`packages/gatehouse/lib/gatehouse/heavy_run.ex:326`).

What exists: `testing/FR-1006` reruns a failed test file alone and leaves
a pass alone `warned`; `testing/FR-1349` reruns an overloaded step once on
a calmer seat; `schedule-gate-work-by-measured-cost` (approved, 0 of 16
tasks ticked) orders steps by measured cost and packs workers
(`testing/FR-1219`, `FR-1220`) and leaves admission by a host budget to
`keep-the-loop-host-inside-its-memory`, which covers the loop host, not
the check host. The gap is admission on the check host by what admitted
runs cost, and a wall that cuts the alone reruns and turns a load red into
a train red.

The owner approved the proposal on 2026-11-26 (translated: "Yes, apply
them all").

## What Changes

- **Admission by measured cost (`testing/FR-1571`).** Before it takes a
  seat, `lagrange-lane-gate` reads the measured cost of the run (the
  median CPU seconds per wall second of the last five runs of the same
  repository and gate, from the gate's `gate_step` records), adds the
  costs of the runs already admitted on the host, and admits the run only
  when the sum fits the host's effective cores times
  `LANE_GATE_COST_PER_CPU` (default 1.0). Otherwise the run waits in the
  heavy queue with its place and the cores it waits for printed, as the
  load wait does today. A run with no history counts as the largest
  measured cost of its repository.
- **The wall never cuts alone reruns into a red (`testing/FR-1572`).**
  When a run reaches its wall while alone reruns of `testing/FR-1006` are
  pending or running, or while the host's load is over its ceiling, the
  gate ends with exit 75 and the verdict `overload` naming the pending
  reruns, not exit 124, so a train requeues the entry instead of holding
  it red. The alone reruns are not counted in the suite's wall: they get
  their own budget, `GATEHOUSE_ALONE_WALL_S` (default 900 s).

## Non-Goals

- Changing step order or worker packing: `testing/FR-1219`, `FR-1220`.
- Raising a test's 180 s timeout or quarantining a test.
- Admission on the loop host: `keep-the-loop-host-inside-its-memory` and
  `admit-coders-and-agents-by-measured-load`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1571` and `testing/FR-1572`.

## Impact

- `lagrange_host`: the `loop_host` role's `files/lagrange-lane-gate`
  (admission and wall exit) and its tests.
- `gatehouse`: `Gatehouse.HeavyRun` (the admitted cost ledger),
  `Gatehouse.Tests.Lanes` (the alone rerun budget), `usage-rules.md`.
- Tests: `packages/lagrange_host/test/loop_host_lane_gate_cost_admission_test.exs`
  and `packages/gatehouse/test/gatehouse/tests/alone_rerun_wall_test.exs`
  (new).

The apps touched are `lagrange_host` and `gatehouse`; the `lagrange_host`
role is `loop_host`. No resource module is touched.

## Consumers

- RESHER and every product gated on the check host (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`):
  fewer wall cuts, with
  no file of theirs changed.
- The train: an `overload` verdict requeues the entry
  (`coding-loop/FR-850`).

Cost: one admission rule and one record pair in the lane gate script, one rerun budget in the test lanes.
Escape hatch: LANE_GATE_COST_PER_CPU=0 turns the cost rule off and leaves the load ceiling alone.

## Metric

- `peak_load_ratio`: the highest one-minute load over the effective
  cores sampled during admitted runs, per day. Baseline 51 over 32 = 1.6
  on 2026-11-26 (rswave4). Target at most 1.0, falsified by a day over
  1.2.
- `wall_cut_with_alone_pending`: runs stopped at their wall while alone
  reruns were pending. Baseline 1 on 2026-11-26. Target 0.

## Open Questions

- Which cost measure? Options: (a) CPU seconds per wall second from the
  run's own records; (b) the peak one-minute load seen during the run.
  Recommendation: (a), a peak load counts the other runs too.
- Should an `overload` end rerun at once or wait for the queue? Options:
  (a) back into the heavy queue at its old place; (b) at the end.
  Recommendation: (a), the run was admitted once already.
