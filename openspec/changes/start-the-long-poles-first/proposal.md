## Why

A full `affected` step ends when its longest item ends, and today the
longest items start last. The queue of `testing/FR-1243` is ordered by
rank first and by predicted time only within a rank, and in a full run
almost every file ranks `:last` or far from the change, so the long poles
wait behind short, nearer items. In the dev1 prepush `7ae68a9f`
(2026-11-17, design.md, Evidence) the item holding
`ops/test/test_kit_build_test.exs` (312 s, one sync test) started between
433 s and 553 s, and the `lagrange_host` item holding
`loop_host_prepush_test.exs` (189 s) and `loop_host_checkouts_test.exs`
(151 s) started between 613 s and 793 s; the suites ended near 1150 s,
which is about the late start plus their own length.

## What Changes

- **The long poles start first (`testing/FR-1360`).** An item whose
  predicted time is at least a share (default one half) of the step's
  predicted wall time starts before every other item but a rank-0 item,
  longest first. The rest of the queue keeps the order of
  `testing/FR-1243`.
- **The start line names them.** The step prints each item it moved
  ahead with its predicted time, so a reader sees why the order changed.
- **A setting turns it off.** `tests: [long_pole: 0]` restores the rank
  order; `long_pole: 0.3` widens it.

## Non-Goals

- Selection, ranks and the cut of items (`testing/FR-1073`,
  `testing/FR-1243`, `testing/FR-1304`, `testing/FR-1331`).
- Admission: how many lanes run at once stays with `testing/FR-1242` and
  `testing/FR-1305`, and the seat admission drafted on `draft/rules-gates`.
- Making the predictions honest under load: that is
  `record-test-durations-with-the-host-load`. This change reads the
  predictions as they are; a uniform inflation keeps their order.
- Splitting the long poles themselves
  (`run-the-sync-test-modules-async-and-split-the-long-poles`,
  `spend-the-prepush-on-what-changed` task 5.1,
  `split-the-last-long-pole-test-files`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1360` (added). It refines the order of
  `testing/FR-1243` (of `spend-a-gates-wall-time-on-its-idle-cores`, not
  yet archived) without modifying it: rank order still holds among the
  items below the share.

## Impact

- gatehouse: `Gatehouse.Tests.Lanes.affected_lanes/4` (the queue sort and
  the start line) and `Gatehouse.Tests.Settings` (the `long_pole:` key).
- No product edit; every product's gate gets it with the package.

## Metric

ESTIMATED, from the progress ticks of `prepush-7ae68a9f.log`: the two
bounding items started 430 to 790 s into the step. Started at 0 s, the
suites would end near the larger of the longest item and the CPU work
over the admitted lanes. Expected saving 300 to 500 s per full dev1 run
(E), 0 s on a diff run whose items are all short. Measured by task 3.1:
the start offset of the three longest items, and the step's wall time,
on two full runs before and after. Falsified if the longest item's start
offset stays above 60 s on a full run with at least 4 admitted lanes.
