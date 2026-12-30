## Why

The watch already ends a waiting run whose host and kept work are gone (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:465`). SCR-001 of `free-a-waiting-run-whose-host-is-gone` asked for that rule, and the change was archived on 2026-12-30 without it, so the living spec does not name what the code does.

## What Changes

- **`coding-loop/FR-12424`**: the watch ends a waiting run whose host and kept work are gone.

## Non-Goals

- New behaviour: the code and its tests are on `main`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12424`.

## Impact

- `lagrange_loop`: the tags of `packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs`.

## Consumers

- The orchestrator, who no longer meets an ask nobody can answer.
  Cost: none.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Runs that wait over 7 days for a host that is gone | not measured: the lane cannot read the loop database | 0 |
