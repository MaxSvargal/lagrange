## Why

A full run splits a `:partitioned` lane by a count that a product pins or that `:auto` derives from CPUs
(`testing/FR-1418`, `lagrange@0b943ef47:openspec/changes/partition-a-full-suite-by-its-seats-cores/specs/testing/spec.md:3`).
Neither reads memory. Each part runs under the lane RSS cap (`testing/FR-904`,
`lagrange@0b943ef47:openspec/specs/gates/spec.md:28`; `Gatehouse.Tests.Watch.cap/0`,
`lagrange@0b943ef47:packages/gatehouse/lib/gatehouse/tests/watch.ex:15`, `GATEHOUSE_LANE_RSS_CAP`, default 4096 MB). As a
product's suite grows, a part outgrows the cap, is killed with every test green, and the whole prepush is red until a
person pins a higher number. The memory a part takes is already measured: `Watch.cmd/3` hands its `VmHWM` to `hwm:`
(`lagrange@0b943ef47:packages/gatehouse/lib/gatehouse/tests/watch.ex:29`) and `Lanes.record_peak/3` keeps it beside the
durations (`lagrange@0b943ef47:packages/gatehouse/lib/gatehouse/tests/lanes.ex:1492`), but keyed by directory, so every
part of one lane writes one row and admission (`testing/FR-1305`,
`lagrange@0b943ef47:openspec/changes/bound-the-prepush-plan-and-stop-it-at-the-first-red/specs/testing/spec.md:89`)
reads their median, never the largest part, and nothing sizes the count from it.

## Evidence

RESHER, product repository; `ResherGates.TestLanes.partitions/0` pins the count.

- 2026-12-05: 4 parts; `test-2of4` killed at 4108, 4167, 4342 and 5086 MB RSS over the 4096 MB cap on four runs, every
  test green. Hotfix pinned 6 (RESHER 57f753d2f).
- 2026-12-06: the nightly green proof of main 03df126ed9 went red, `test-4of6` killed at 4370 MB RSS after 7165 tests,
  every test green. The red marker stood 17 h. Hotfix pinned 8 (RESHER lane rsparts8-1206).
- The serial lane was hit the same way (RESHER hotfix rsserial2-1205, 4226 MB).
- Each pin is a guess that the next suite growth breaks again, and each break costs a red main and a person's hotfix.

## What Changes

- **`testing/FR-2062`: each part's peak is recorded by part.** The lane runner records each lane's peak RSS under the
  lane's name and its partition count (`test`, 4 of 4) beside the durations store, the last five, and records it also
  when the part is killed at the cap. The directory row of `testing/FR-1305` stays as it is.
- **`testing/FR-2060`: an unpinned count follows the recorded peaks.** When neither the lane table's `partitions/0`,
  `GATEHOUSE_TEST_PARTITIONS` nor a numeric `tests: [partitions:]` sets the count, the count of `testing/FR-1418` is the
  larger of the `:auto` count and the smallest count at which the largest recorded part, scaled by the recorded count
  over the new one, stays under 80% of the cap. With no part recorded it is the `:auto` count.
- **`testing/FR-2061`: a part near or over the cap is a sizing fault, not a red suite.** A part whose peak passes 80% of
  the cap is a warning line in the run's report naming the part, its peak, the cap and the count the next run takes. A
  part killed at the cap whose log shows no failing test is run again as two halves of its files; when both halves
  pass under the cap the lane is green and the report names the sizing fault and the next count. A half that is killed
  or fails keeps the run red, as today: the cap still catches a runaway.

## Non-Goals

- Changing the cap, its default or the kill (`testing/FR-904`).
- Admission and lanes at once (`testing/FR-1242`, `testing/FR-1305`): the pool still decides how many parts run at
  once.
- The item merge of the affected queue: `merge-small-lanes-within-the-memory-cap` (draft, `testing/FR-1491`) sizes
  merged items by recorded peaks; this change reads the same store, keyed by part.
- A new setting or variable: the 80% share is a constant.

## Capabilities

- `testing`: `testing/FR-2062`, `testing/FR-2060`, `testing/FR-2061` added; `testing/FR-1418` keeps its order of pinned counts.

## Impact

`packages/gatehouse`: `Gatehouse.Tests.Lanes` (`full_run_partitions/2`, `record_peak/3`, `over_cap/2`, the part run),
`Gatehouse.Tests.Store` (a `:part_peak` tier beside `:peak`). `Gatehouse.Tests.Watch` is read, not changed.

## Consumers

- `packages/gatehouse/lib/gatehouse/tests/lanes.ex` (Axonn and Reelsberry): `LagrangeTestKit.Lanes` marks every plain lane `:partitioned` and pins nothing, so each
  lane's count follows its recorded peaks with no edit (`packages/gatehouse/lib/gatehouse/tests/lanes.ex`).
  Cost: none until a part's peak passes 80% of the cap.
  Escape hatch: `GATEHOUSE_TEST_PARTITIONS` or `tests: [partitions:]`.
- RESHER: drops `ResherGates.TestLanes.partitions/0`; its `test` lane takes its count from its recorded peaks, and a
  part that outgrows the cap turns the next run's count up instead of turning main red. Its serial lane is sized this
  way only once its table marks it `:partitioned`.
  Cost: on the first unpinned run without records the count is `:auto`; a killed part costs one rerun of its files
  in two halves.
  Escape hatch: `partitions/0` or `GATEHOUSE_TEST_PARTITIONS`, as now.
