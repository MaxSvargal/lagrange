## Why

A hotfix that only added one openspec change dir (lgapprove4, 03:40Z) moved main. That requeued train186 and train187 with "base moved" although they touched none of its paths (`~/orch/trainq/events.log:2984` and `:2992`; 12 such rows that night). A train in flight then restarts its whole gate for nothing.

Approved `refresh-a-queued-prepush-on-a-moved-main` (`testing/FR-1316`, `packages/gatehouse/lib/gatehouse/base_refresh.ex:58`) refreshes a prepush inside its seats when the base moved. It does not tell the queue to keep the train: the queue still requeues the entry.

## What Changes

- **`coding-loop/FR-1890`: a hotfix that shares no path with a train in flight does not requeue it.** When a hotfix's changed paths do not meet any path of the train's entries, the queue rebases the flight onto the new main and keeps gating. On any shared path, or a failed rebase, it falls back to the requeue.

## Non-Goals

- Changing what a train proves: the rebased tree is gated like any other.
- Hotfixes that share a path: they requeue as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1890`.

## Metric

- `trains_requeued_by_a_disjoint_hotfix`: trains requeued "base moved" by a hotfix sharing no path. Night of 2026-11-29: at least 2 (train186, train187). Target 0.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` (the base-moved decision), tests in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_flight_test.exs`.

## Consumers

- The land queue: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` decides requeue or keep when main moves.
- The orchestrator: stops seeing "base moved" requeues for disjoint hotfixes.

Cost: about 1 task in `gatehouse_openspec`, one merge commit per kept flight.
Escape hatch: `land: [keep_flight: false]` requeues on every base move, as today.
