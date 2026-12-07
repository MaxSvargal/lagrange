## Context

`Gatehouse.Tests.Lanes.full_run_partitions/2` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2644`) takes a pinned
count or `:auto` from CPUs. `record_peak/3` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1492`) keeps the last
five `VmHWM` readings per directory in the durations store; `over_cap/2` (same file, line 1636) names a killed lane.

## Goals / Non-Goals

**Goals:** a product that pins no count never sees a part killed for size twice; a green part killed for size does not
turn the run red. **Non-goals:** the cap, admission, the affected queue's item merge.

## Decisions

- **D1. One record, keyed by part.** A `:part_peak` tier of `Gatehouse.Tests.Store` beside `:peak`, keyed
  `LANE@N/K`, last five; the count reads the largest of the latest count's rows.
- **D2. Linear scale.** A part's peak is taken to scale with its share of the files: `n` is the smallest with
  `ceil(r * p / n) <= 0.8 * cap`. It overestimates (the BEAM's base memory does not split), which errs toward one
  part more.
- **D3. Halves, not a new count, for the rerun.** The killed part's files run again as two halves under the same cap;
  the next run takes the derived count. One rerun level; a half killed again is a runaway.
- **D4. 80% is a constant**, not a setting: no new switch.

## Risks / Trade-offs

- [A real leak in a green part is hidden by the rerun] -> each half still runs under the cap, and the report names the
  sizing fault on every run, so a leak that grows shows as a rising count.
- [The count rises without bound for a leaking suite] -> it is held at the lane's test files.

## Migration Plan

No data. Products drop `partitions/0` when they want the derived count. Rollback: revert; a pinned count is unchanged.

## Open Questions

- Should the serial (non-`:partitioned`) lane get the two-half rerun too? Recommended: no, it has no count to raise;
  its table marks it `:partitioned` first.

## Reuse record

`Gatehouse.Tests.Store.record_duration/5` and `durations/2`, `Gatehouse.Tests.Watch` `hwm:`, `over_cap/2`, the
`:auto` count of `testing/FR-1418`.

## Forward review

### Related changes

- `partition-a-full-suite-by-its-seats-cores`: required (`testing/FR-1418`).
- `merge-small-lanes-within-the-memory-cap`: related; reads the same store by file.
- `bound-the-prepush-plan-and-stop-it-at-the-first-red`: related (`testing/FR-1305` reads the directory row).

### Options

Two-way door: a pinned count still wins.

### Load and time budget

One store read when the lanes are built; a killed green part costs one rerun of its files.

### Complexity

O(parts) to pick the count.

### Resource bounds

Five rows per part key; the count is held at the lane's test files.

### Recursion and re-entry

One rerun level; a half is never split again.

### Failure and degraded mode

No readable record: the `:auto` count.

### Security and tenancy

n/a: local test records.

### Public interface

The report's warning and sizing-fault lines. No new setting or variable.

### Observability

The report names each part near the cap, each sizing fault and the next count.

### Second and third step

The serial lane, once partitioned; `merge-small-lanes-within-the-memory-cap` reading the same per-part record.

### Grounding

`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1492`, `packages/gatehouse/lib/gatehouse/tests/lanes.ex:2644`,
`packages/gatehouse/lib/gatehouse/tests/watch.ex:15`.
