## Why

Rank splitting makes many tiny items, and every item pays its own BEAM
start, its own admission and a place in the tail. Test speed research of
2026-11-17 (`test-speed-research.md` sections 1.3 and 1.4, from lane
logs of the Mac and dev1 prepush runs read that day):

- 28 to 41 of 46 to 75 items in each of five Mac `affected` runs ran
  under 10 s of ExUnit time; in gl-6040-29122 39 of 74 items took 171 s
  of lane wall for 61 s of ExUnit time.
- The start of one item (lane wall less ExUnit time) had a median of 1.3
  to 1.9 s on an idle Mac, 15 to 33 s on a Mac that ran another heavy
  step (gl-58037, gl-66132, gl-5620), and 8.5 s on dev1 with a p90 of
  52.8 s (prepush-7ae68a9f: 40 lanes, 882 s of start in 6,628 s of lane
  wall). `lagrange_web_kit-r0` took 53 s of wall for 0.2 s of tests.
- The tail after the last item of 10 s or more lasted 105 to 126 s, with
  0.1 to 5 lanes running on 14 cores.
- The cause is in `Gatehouse.Tests.Lanes.affected_lanes/4`
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex`; the figures are in
  design.md, `## Evidence`): one item per
  directory per rank per cut, and the `item_floor` merge of
  `testing/FR-1304` works only within one directory and rank.
  `lagrange_test_kit` appears as r1, r2, r3 and r4.

## What Changes

- **Small items of a directory merge across ranks** (`testing/FR-1331`).
  After ranking, items of one directory, one kind and one build
  environment whose predicted time is below a floor become one item. The
  merged item runs at the lowest rank of its files, starts its files in
  rank order, and a failure in it names the file and the file's own rank.
- **The floor is measured** (`testing/FR-1332`). Each item's start
  overhead is recorded per directory and printed in the step report; the
  floor is ten times the directory's median recorded start overhead, held
  between 10 s and 60 s, and the `item_floor` seconds before any is
  recorded.

## Non-Goals

- Selection of tests, the cut within one rank (`testing/FR-1243`,
  `testing/FR-1304`), the weakened gate of fewer generated cases.
- Lanes that wait for a slot after a stop and compile once per run
  (P1 and P2 of the research, lane `test-lanes-fast`).
- The start itself (P6: template database, preload).
- Machine-global items (their own item per directory), and the fixed
  partitions of a serial lane: never merged with other kinds.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1331` and `testing/FR-1332` (added).

## Metric

- Items per Mac `affected` run under 10 s of ExUnit time: 28 to 41 in the
  five runs read; target at most 8. Tail after the last item of 10 s or
  more: 105 to 126 s; target under 60 s. Estimate, not measured: 40 to 60
  s of lane time saved idle, several hundred lane-s under load, about 250
  lane-s per dev1 run. Falsified by the step report's per-item overhead
  lines of three runs after the change showing more than 15 items under
  10 s of ExUnit time in a run whose selection was as wide.

## Impact

- gatehouse: `Gatehouse.Tests.Lanes` (`affected_lanes/4`, the cut and
  its new merge), `Gatehouse.Tests.Store` (a boot overhead row),
  `Gatehouse.Tests.SerialReport` (the overhead lines), `Gatehouse.Tests.Settings`
  (a `merge_floor:` key).
- `lane/test-lanes-fast` also edits `Gatehouse.Tests.Lanes`, in the lane
  run and compile code; this change touches the queue builder only.
- No product edit; every product's gate gets it with the package.
