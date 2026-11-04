Deferred: no stream spends without converging yet, since no loop runs unattended on the base. Build it when a product runs the loop overnight and its `report` shows a stream past a ceiling it would set.

## Why

The loop finishes and merges changes by itself
(`review-and-land-a-finished-change`). A loop that spends without
converging then has no owner at night: a stream whose tasks keep needing
repairs or parking burns the subscription window on work that will end
in an ask anyway, and `report` shows it only the next day.

## What Changes

- **Numbers hold a stream.** Over its last tasks, a stream whose median
  tokens per converged task passes `cost_ceiling`, or whose share of
  parked tasks passes `park_ceiling`, is held with the number. A person
  lifts it with `resume --stream`.

## Non-Goals

- Reverting a red base. A finish lands one rebased, re-graded branch at a
  time (`coding-loop/FR-032`), so a red base after a finish is rare, and
  `git bisect run` over the recorded heads finds it if it ever happens.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-031`.

## Impact

- `packages/lagrange_loop`: the stream breaker.

## Consumers

- RESHER: a stream that spends without converging stops by itself.
  Cost: none. Escape hatch: no `cost_ceiling` and `park_ceiling: 1.0`.
- axonn, Reelsberry. Cost: none until they adopt the loop.
