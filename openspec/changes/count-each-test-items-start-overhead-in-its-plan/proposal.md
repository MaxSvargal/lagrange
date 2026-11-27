## Why

The prepush `affected` step of train38 (2026-11-26, design.md, Evidence)
ran 38 items whose lanes took 3265 s together; 1997 s of that was start
overhead (the lane's wall time less the ExUnit time it printed,
`testing/FR-1332`) and 1306 s the predicted test time. The 25 items of
`packages/lagrange_loop` paid 1714 s of it, 34 to 150 s each, mostly for
one to ten files predicted at 40 s. The step's wall time was 274 s
against a 124 s bound, at 14.9 cores of 32, with 23 items at once
"held there by memory".

Two things let this happen. The bound and the plan count only predicted
ExUnit time: `Gatehouse.Tests.Lanes.wall_bound/2` takes `total_ms` and
`longest_ms` of the predictions
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:413`). And the merge
floor of `testing/FR-1331` is capped at 60 s
(`packages/gatehouse/lib/gatehouse/tests/start_overhead.ex:16`, used at
`:67`), so a directory whose start overhead alone is 60 s or more never
merges two 40 s items. The recorded overhead is one number, so no reader
can tell whether it is the BEAM start, the database clone of
`LagrangeTestKit.Database` (`STRATEGY FILE_COPY` from a template,
`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:553`), the
application start in `test_helper.exs` or CPU waiting at load. The
packages without a database (`ops`, `gatehouse`) pay 5 to 9 s; every
package with one pays 34 s or more.

## What Changes

- **The plan counts each item's start overhead (`testing/FR-1563`).**
  An item's planned cost is its predicted ExUnit time plus the recorded
  median start overhead of its directory. The queue order, the wall
  bound of `testing/FR-1243` and the merge of `testing/FR-1331` use that
  cost. A directory's merge floor is at least twice its median start
  overhead, so the 60 s cap of `testing/FR-1332` no longer keeps items
  apart whose overhead is larger than their tests.
- **The start overhead is measured in phases (`testing/FR-1564`).** Each
  item records and prints four parts of its overhead: from the lane's
  start to the first line of `test_helper.exs`, the database setup
  (template check and clone), the rest of the helper, and the load of the
  test files before the first test. The step's report prints the sum of
  each phase over the items, so the fix for the largest phase is chosen
  by its number.

## Non-Goals

- Changing how a database is cloned or an application booted: a
  follow-up names the phase task 3.1 finds largest.
- The long poles that bound a step: `start-the-long-poles-first` and
  `run-the-sync-test-modules-async-and-split-the-long-poles`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1563` and `testing/FR-1564` (added). FR-1563
  lifts the 60 s cap of `testing/FR-1332` for a directory whose own
  overhead passes it.

## Impact

- gatehouse: `Gatehouse.Tests.Lanes` (plan cost, `wall_bound/2`),
  `Gatehouse.Tests.StartOverhead` (floor, phases).
- lagrange_test_kit: `LagrangeTestKit.start/1` prints the phase marks a
  lane reads (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:246`).

## Metric

MEASURED baseline (train38 prepush log): 1997 s start overhead over 38
items, 1714 s of it in 25 `lagrange_loop` items; `affected` wall 274 s
against a 124 s bound. Train39: 1013 s over 48 items. RESHER rstrain14:
125 to 154 s per item, the same measure. Target, on a train of
train38's size: overhead sum at most 800 s and `affected` wall at most
160 s, about 2 min saved per train, and its CPU freed for the steps
beside it. The gate proves it: task 3.1 reads three train prepush logs
after the change; falsified if the overhead sum of a train with 25 or
more `lagrange_loop` files is above 800 s.
