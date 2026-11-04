## Why

The loop finishes and merges changes by itself
(`run-a-change-through-a-coding-loop`), and some of them are approved by
a person's standing rule (`approve-small-work-by-a-standing-rule`). Two
failures then have no owner at night:

- **A red base.** Every finish grades the rebased branch, yet a base can
  still turn red: a flaky step, a time-dependent test, or two changes
  whose combination no single gate run saw. Today every next start
  refuses on the red base (`coding-loop/FR-021/S2`) and the loop stops
  until a person reads logs, which is the code reading a person no
  longer does.
- **A loop that spends without converging.** A stream whose tasks keep
  needing repairs or parking burns the subscription window on work that
  will end in an ask anyway. `report` shows it the next day.

## What Changes

- **The loop repairs a red base it caused.** It reruns the failing steps
  once: a step that passes is a flake for the quarantine, not a reason to
  revert. Otherwise it bisects from the last base commit it saw green,
  and when the first red commit is a merge it made, it reverts that
  change in one commit, grades the revert and fast-forwards the base.
  The reverted change is approved again with the failure as its repair,
  so the watch runs it again. A second revert parks it. A red commit the
  loop did not make is never reverted; the loop asks.
- **Numbers pause a stream.** Over its last converged tasks, a stream
  whose median tokens per converged task passes `cost_ceiling`, or whose
  share of parked tasks passes `park_ceiling`, is paused with the number.
  A person resumes it.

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

- `packages/lagrange_loop`: the green-commit record, the bisect and
  revert under the merge lock, the stream breaker.

## Consumers

- RESHER: a red `develop` at night heals or asks by itself. Cost: none.
  Escape hatch: `revert_red_base: false`.
- axonn, Reelsberry. Cost: none until they adopt the loop.
