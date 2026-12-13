## Context

See proposal.md, Why. `Gatehouse.Tests.Watch.cmd/3` kills a lane's process tree past the cap and reports `:killed` with its peak; the lane runner's `over_cap/3` turns each killed lane with a non-zero status into a failure line. The lane's test output, and so its summary line, is already read by the runner for its verdict.

## Evidence

- `packages/gatehouse/lib/gatehouse/tests/watch.ex:15`: `cap/0`, the 4 GB default and `GATEHOUSE_LANE_RSS_CAP`.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1696`: `over_cap/3`, where a killed lane becomes a red line.
- `packages/gatehouse/lib/mix/tasks/gatehouse.deps_drift.ex:1`: the drift report that reads Hex over the network.

## Goals / Non-Goals

**Goals:** a lane whose suite already passed is not red for its memory peak; the peak still reaches the budget and an alert.

**Non-Goals:** changing the cap's value; the `deps_drift` step, which waits for a person to name its gate (task 2.1).

## Decisions

- D1. The alert keys on the summary printed before the kill, `N tests, 0 failures`: it is the one signal that the suite finished. A kill before the summary stays red, since unfinished tests prove nothing.

## Risks / Trade-offs

- A real leak in a green lane is an alert, not a red; the alert names the lane, its peak and the cap where the next stage reads alerts.

## Forward review

### Related changes

- `merge-small-lanes-within-the-memory-cap` and `size-the-test-partitions-from-recorded-peaks` read the same peaks; this change keeps recording them.
- `catch-dependency-drift-on-main-each-night` and `refresh-dependencies-on-each-advisory-from-a-warm-registry` own when drift is checked; task 2.1 waits on the gate they and a person settle.

### Options

Two-way door: the alert is one branch in the runner's verdict; removing it restores the red.

### Load and time budget

One match of the summary line already in memory per killed lane; no new sampling.

### Complexity

O(killed lanes) per run, today 0 to 2.

### Resource bounds

No new process, file or connection; the alert is one line in the run's existing record.

### Recursion and re-entry

None: the verdict runs once per run and starts nothing.

### Failure and degraded mode

A summary the runner cannot read counts as no summary, so the lane fails as today.

### Security and tenancy

n/a: gate tooling on the developer's own checkout; no secret or tenant data.

### Public interface

`testing/FR-904` changes its verdict for a green killed lane; `GATEHOUSE_LANE_RSS_CAP` and the failure line are unchanged.

### Observability

The run's alert line names the lane, its peak and the cap; the budget's recorded peak shows the trend.

### Second and third step

Task 2.1 runs `deps_drift` from the hex cache once a person names its gate. At 10x lanes the alerts may justify a per-lane cap from recorded peaks (`size-the-test-partitions-from-recorded-peaks`).
