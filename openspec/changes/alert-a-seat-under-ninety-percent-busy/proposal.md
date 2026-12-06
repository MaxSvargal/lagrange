## Why

The owner, 2026-12-06 (translated): "the best parallelism and load levelling? an endless coding conveyor with no
stops?" `keep-each-seat-full-of-coding-sessions` measures each seat's coding share (`coding-loop/FR-562`) and raises
an item when a seat has been below its target for 30 minutes with nothing that refills it (`coding-loop/FR-564`). A
seat at target can still idle: its lanes wait on gates, asks or dependencies while work is startable, and no item
says so. RESHER (orchestrator, 2026-12-06): 79% of task time waits on a dependency; gate time on 2026-12-05 was 77%
not green.

The figures and where they were read are in design.md, Evidence.

## What Changes

- **One item for a busy share under 90% with work waiting (`coding-loop/FR-2067`).** When a seat's coding share over
  the last 60 minutes is under 90% and startable work existed in every one of those minutes, the loop opens one item
  for the seat naming the share, the idle slot-minutes by cause and the top cause, and closes it when the share over
  60 minutes is back at 90%.

## Non-Goals

- Refill acts: `coding-loop/FR-563` and lane lgroutine-1206's steward rules.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2067` (added).

## Metric

- Seat-hours with a coding share under 90% while work was startable. Baseline to measure in task 2.1. Target: each
  such hour has an open item naming its cause.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/seat.ex`, `inbox.ex`.
