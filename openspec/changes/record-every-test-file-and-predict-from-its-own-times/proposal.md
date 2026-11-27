## Why

The test store misreads three kinds of file, and every later run pays for
it (`packages/gatehouse/lib/gatehouse/tests/recorder.ex`,
`packages/gatehouse/lib/gatehouse/tests/prediction.ex`; see `## Evidence`):
a file that defines no test is never recorded, so it is selected and boots
a lane on every run; a file with no duration row is predicted from its
directory's median, not from its own per-test rows; and a machine-global
item of a table with no serial lane reads the plain tier, while a mixed
file's plain run is stored as machine-global. The cut and the order of the
lanes (`testing/FR-1304`, `testing/FR-1360`, `testing/FR-1508`) are only
as good as these numbers.

## What Changes

- **A file that ran and holds no test is recorded as skipped
  (`testing/FR-1510`)**, so the next run with the same key does not select it.
- **A prediction uses the file's own data first (`testing/FR-1511`):** the
  sum of the file's recorded per-test times before the directory median,
  the tier the item runs in when it reads durations, and the parts that
  actually passed when it records one.

## Non-Goals

- Load-scaled durations (`record-test-durations-with-the-host-load`).
- The cut of items itself.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1510`, `testing/FR-1511` (added).

## Impact

- gatehouse: `Gatehouse.Tests.Recorder` (`record_passes/2`, `note/4`),
  `Gatehouse.Tests.Prediction.fill/4`, the tier read in
  `Gatehouse.Tests.Lanes.affected_lanes/4`.

## Metric

ESTIMATED: about 40 s wall and 54 of 63 lane seconds on a narrow Lagrange
diff (dwr-1125b), 62 s of boot on Axonn (`domain_test.exs`); predictions
of the machine-global items within a factor of 2 of their run. Measured by
task 3.1. Falsified if a zero-test file is selected on a second run with
an unchanged key.
