## Why

Lane storefix-1126 (2026-11-27) found that the writer of lane lgmerge-1126 stores `{:at_load, ms, factor}` tuples, and that main's reader failed on them: `Store.test_durations/1` raised `protocol Enumerable not implemented for Tuple` on a `:tests` row, and mixed lists such as `[{:at_load, 13748, 1.0}, 900]` made a median or `Enum.max` return a tuple that later hit `div/2` (`~/lanes/storefix-1126.md`, "Cause, as read in the code"). storefix-1126 made the reader tolerant (c8f6e0814); platform ask A8 of lane asks-1127 is the writer's half: refuse a sample of no known shape when it is written.

`packages/gatehouse/lib/gatehouse/tests/store.ex:93` on main keeps a sample that is neither an integer nor a tuple bare (`else: ms`), so a float or a foreign term reaches the file. `testing/FR-1361` of `openspec/changes/archive/2026-12-29-record-test-durations-with-the-host-load/specs/testing/spec.md:3` (approved) makes the `{:at_load, ms, factor}` envelope legitimate; the refusal is on the value inside it.

## What Changes

- **The writer refuses unknown shapes (`testing/FR-1580`).** `record_duration/4` writes only: an integer, for every tier other than `:tests` and `:prediction`; a map of integer times, for `:tests`; a triple of integers, for `:prediction`; each bare or as `{:at_load, value, factor}` with a positive number factor. Any other sample returns `:skipped` and writes nothing.
- **A skip is counted.** The store keeps a count of skipped samples per tier, which the duration report prints (`testing/FR-1364`).

## Non-Goals

- The reader's tolerance: storefix-1126 (c8f6e0814, queued).
- The load factor itself: `testing/FR-1361`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1580` (added); it extends `testing/FR-1361`.

## Metric

- Planner crashes on a foreign sample: 2 classes seen (`protocol Enumerable not implemented for Tuple`, arithmetic on a tuple) on 2026-11-26 in affcrash-1126 and storefix-1126. Target 0 new foreign rows.

## Impact

- `gatehouse`: `Gatehouse.Tests.Store.record_duration/4` and the duration report.
