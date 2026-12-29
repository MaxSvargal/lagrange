## Why

The `affected` step of a prepush spends half its wall time on lanes that
do nothing (the numbers and their sources are in design.md, `## Evidence`;
the code is `packages/gatehouse/lib/gatehouse/tests/lanes.ex:540` and
`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1584`). On land/1117c
(Mac, 2026-11-17) the step took 3338 s
(`gate_step` events, events.jsonl). The lane logs show where it went:

- A rank-0 lane failed (a 60 s ExUnit timeout in one gen test), so the
  run stopped starting lanes. The 67 held-back items still each asked the
  slot pool for a slot, waited about 24.4 s for admission (a 30 s settle
  window plus 2 s rechecks), then read the stop flag and reported
  `not_started`. That drain took 1638 s, 50% of the 3292 s step wall
  (lane logs `/tmp/gl-24101-33349`, MEASURED 2026-11-17).
- The held-back rerun then called `run/3` again with `compile: false`
  but not `compile_lanes: false`, so it compiled every lane directory a
  second time seconds after the first pass: 53 s (lane logs
  `/tmp/gl-24101-12876`).
- The first setup compiles the lane directories one after another. Setup
  before the first lane took 53 to 224 s over seven runs, and the 53 to
  79 s runs are the floor of the serial compiles (section 1.2 of the test
  speed research report of 2026-11-17).

In all, about 1690 s of the step (51%) had no test running, against about
1320 s of real test work. The same drain happens on every red or warned
run, in a number of seconds that is the held-back item count times 24 s.
The research report ranks the first two fixes first and second
(proposals P1 and P2), and `stop-a-prepush-at-its-first-cheap-red` makes
early reds more common, so the drain gets paid more often unless it goes.

## What Changes

- **A lane that cannot start leaves the queue at once.** When the stop
  flag of `testing/FR-1073` is set, each lane that waits for admission
  is withdrawn from the slot pool and reports `not_started` within 1 s.
  A lane that reads the flag set takes no slot at all.
- **The held-back rerun does not compile again.** The recursive run that
  starts the held-back lanes on the same tree compiles no lane directory
  again.
- **Lane directories compile side by side.** Directories with their own
  build compile concurrently, up to 4 at a time (`GATEHOUSE_COMPILE_JOBS`),
  and a directory that fails starts no lane, as in `testing/FR-1229`.

## Non-Goals

- Which lanes are held back, their order and what a held-back lane runs
  later (`testing/FR-1073`): unchanged. The gate proves the same lanes.
- Merging small items into fewer BEAMs (`lane/merge-small-test-items`).
  If that lane edits the item planner, the two changes meet only in
  `Gatehouse.Tests.Lanes.run_lanes/3`; this one keeps its edit there
  small.
- The cheap-red stop of a whole prepush
  (`stop-a-prepush-at-its-first-cheap-red`) and its stop flag. If it
  lands first, this change reads its flag and adds none.
- Lane BEAM boot time, sync test modules and long single tests (P4 to P6
  of the report).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1328`, `testing/FR-1329` and `testing/FR-1330`
  (added). They go beyond `testing/FR-1073` (the stop) and
  `testing/FR-1229` (one compile per directory).

## Metric

- Seconds the `affected` step spends on lanes that never start: 1638 s
  on land/1117c (MEASURED 2026-11-17); target under 1 s per held-back
  lane, so under 70 s for 67 items. Falsified by one red run whose
  `not_started` lanes show an admission wait over 1 s
  (`testing/FR-1328/S1`).
- Seconds of compile in a held-back rerun: 53 s; target 0
  (`testing/FR-1329/S1`).
- Setup before the first lane: 53 to 224 s; target the compile of the
  slowest directory plus `table.prepare`. ESTIMATE, not measured: 40 to
  150 s saved per prepush.

## Impact

- gatehouse: `Gatehouse.Tests.Lanes` (`run_lanes/3`, `compile_lane_dirs/3`,
  the slot pool's message handling).
- No gate step, tier or contract changes. The gate proves the same
  lanes on the same tree.
