## Context

`lagrange-lane-gate` decides at a seat claim from the five-minute load:
the ceiling is `nproc` times `LANE_GATE_LOAD_PER_CPU` (1.5)
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:878`,
`over_ceiling` at line 880). A run over its wall is stopped with exit 124
(the header, lines 30 to 34). Inside a run, `Gatehouse.HeavyRun` hands out
machine slots and notes `machine slots: LABEL waits, all N are held`
(`packages/gatehouse/lib/gatehouse/heavy_run.ex:326`). Alone reruns of
`testing/FR-1006` run inside the same wall.

## Evidence

From `~/lanes/rswave4-1126.md` (lane rswave4-1126, 2026-11-26, read only):

- "Red on environment only: `lane-gate: seat 4 of resher ran over its wall
  time of 3600 s; stopped`, exit 124. 178 load rose from 4.6 to 51 during
  the run. The wall cut the gate during the alone reruns."
- line 70 of `rate_rules_property_test.exs`: 180 s timeout in partition
  test-r0-1of7; alone on 130 at load about 50: 1 passed in 24.4 s.
- line 139 of `accounting_policy_property_test.exs`: 180 s timeout in
  test-r0-4of7; alone on 130: 1 passed in 39.1 s.
- 180 s timeouts not run alone before the wall:
  line 35 of `storage_bin_property_test.exs` and four more.
- "A calm 178 (load under 12) is needed for a gate that finishes inside
  the 3600 s wall."

(Those test paths are RESHER's `test/resher/...` files, not Lagrange
paths.) From the brief of this lane: `machine slots: all 32 are held` on
178 during the same day.

## Decisions

### D1 Cost is read from the run's own past

Each finished run already records its steps with seconds; the gate adds
`cpu_s` (from the unit's `CPUUsageNSec`) and `wall_s` per run to its seat
log record. The cost of a new run is the median `cpu_s / wall_s` of the
last five runs of the same repository and gate, in cores. Admission sums
the costs of admitted runs (a file per admitted run under the gate's
state directory, removed at exit) and admits when the sum plus the new
cost is at most the effective cores (`count-a-hosts-effective-cores-in-its-load-rules`)
times `LANE_GATE_COST_PER_CPU`. The load check stays as a second guard
for load from other accounts. Alternative: a fixed seat count. Rejected:
a precommit and a RESHER prepush differ by an order of magnitude.

### D2 An overload end is a retry, not a red

At the wall, the gate reads the run's progress file: when alone reruns are
pending or running, or the last load sample is over the ceiling, it ends
with exit 75 and writes the verdict `overload` with the pending reruns,
which `coding-loop/FR-850` reads as a refusal at the gate's door (the
entry goes back to its place). The alone reruns run after the suite's
wall under their own `GATEHOUSE_ALONE_WALL_S`; a test that fails alone
inside it is still a red.

## Risks / Trade-offs

- A host with little history admits conservatively (the largest cost);
  the first day after a change of products is slower.
- An `overload` that repeats on every run could hide a real slowness;
  the daily `wall_cut_with_alone_pending` and the seat logs show it, and a
  later change may open an item for it.
