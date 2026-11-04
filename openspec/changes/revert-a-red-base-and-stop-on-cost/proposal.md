## Why

The loop finishes and merges changes by itself
(`run-a-change-through-a-coding-loop`), and some of them are approved by
a person's standing rule (`approve-small-work-by-a-standing-rule`). Two
failures then have no owner at night:

- **A red base.** Every finish grades the rebased tree, yet a base can
  still turn red: a flaky test, a time-dependent test, or two changes
  whose combination no single gate run saw. Today every next start
  refuses on the red base (`coding-loop/FR-021/S2`) and the loop stops
  until a person reads logs, which is the code reading a person no
  longer does.
- **A loop that spends without converging.** A stream whose tasks keep
  needing repairs or parking burns the subscription window on work that
  will end in an ask anyway. `report` shows it the next day.

## What Changes

- **The watch grades each new base head** with the base check of
  `coding-loop/FR-021`, so a red base is found when it happens, not at
  the next start.
- **The loop repairs a red base it caused.** It reruns the failing tests:
  one that passes is a flake, and a person is asked to tag it for
  quarantine. Otherwise it bisects over the base heads its finishes
  recorded, and when the first red head is a finish it made, it reverts
  that change as `runner`, grades the revert and fast-forwards the base.
  A person-approved change comes back approved with the failure as its
  next run's findings; a rule-approved change comes back a draft for a
  person, and its rule is paused. A conflict, a second revert or a
  person's commit parks with an ask.
- **Numbers hold a stream.** Over its last tasks, a stream whose median
  tokens per converged task passes `cost_ceiling`, or whose share of
  parked tasks passes `park_ceiling`, is held with the number. A person
  lifts it with `resume --stream`.

## Non-Goals

- Reverting a person's commit.
- Fixing a red base forward with a coder: the revert is mechanical, the
  fix goes through the normal loop.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-030` and `coding-loop/FR-031`.

## Impact

- `packages/lagrange_loop`: the base check on each new head, the bisect
  and revert under the merge lock, the revert-of-revert at a run's start,
  the stream breaker.

## Consumers

- RESHER: a red `develop` at night heals or asks by itself. Cost: none.
  Escape hatch: `revert_red_base: false`.
- axonn, Reelsberry. Cost: none until they adopt the loop.
