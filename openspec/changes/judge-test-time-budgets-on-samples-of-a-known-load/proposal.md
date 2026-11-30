## Why

The `time_budget` step (`testing/FR-1103`) warned on 720 test files in
the train38 prepush and on 721 in train39 (2026-11-26), the first of
them `packages/gatehouse/test/gatehouse/api_events_test.exs`: "median
2845 ms against a 2000 ms budget". Every train repeats the same list, so
no reader acts on it, and a file that really got slower is lost in it.

The medians come from `Gatehouse.Tests.Store.record_duration/4`, which
keeps a file's last wall times with no word on the load they ran at
(`packages/gatehouse/lib/gatehouse/tests/store.ex:87`), and
`Gatehouse.Tests.TimeBudget.judge/2` compares that median with the
file's budget times 1.2 (`packages/gatehouse/lib/gatehouse/tests/time_budget.ex:85`).
The samples are taken inside prepush suites that run 13 to 23 items at
once at 14.9 cores of 32 (train38 `affected`), or on a lander host at
load 30 to 60 on 32 CPUs. `LagrangeTestKit.Load`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/load.ex:1`,
`scale-test-waits-by-the-host-load`) already reads that load once per
run to scale waits; nothing records it with the durations.

## What Changes

- **A duration sample carries the load it ran at, and a budget judges
  only samples of a low load (`testing/FR-1565`).** Each sample the
  store keeps records the run's load factor of `LagrangeTestKit.Load`
  (load per logical CPU, 1 to 8). `time_budget` takes a file's median
  over its samples with a factor of at most 1.5; a file with no such
  sample is not judged, and the step prints one line with their count
  instead of one row per file. A sample recorded before this change has
  no factor and counts as unknown, not as low.

## Non-Goals

- Scaling a budget by the load: CPU contention is not linear in the
  load, so a scaled median would still judge noise.
- Changing any budget or the 1.2 margin.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1565` (added); it narrows the samples
  `testing/FR-1103` judges.

## Impact

- gatehouse: `Gatehouse.Tests.Store` (a sample's load factor),
  `Gatehouse.Tests.TimeBudget` (the filter and the summary line).
- lagrange_test_kit: `LagrangeTestKit.Load` gives the factor the lane
  records.

## Metric

MEASURED baseline: 720 and 721 files reported over budget in the
train38 and train39 prepush (`time_budget` row). Target: at most 50
files reported on a train whose diff touches no test, with every
reported file's median taken at a factor of at most 1.5. Wall time
saved: none directly (the step took 24 to 37 s and warns); what it
saves is a reader's time and a real regression's visibility. The gate
proves it: task 2.1 reads the `time_budget` row of three train prepush
logs; falsified if any reports more than 50 files or a file whose
samples are all above the factor.
