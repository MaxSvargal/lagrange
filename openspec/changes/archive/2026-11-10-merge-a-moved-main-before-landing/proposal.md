## Why

`mix lagrange.land` (`coding-loop/FR-249`) checks that `origin/main` is
an ancestor of the landing tree only after both gates have run. On
2026-11-09 main moved during the run four times, and each time the
person merged `origin/main` by hand and reran every gate, about 20
minutes each.

## What Changes

- `mix lagrange.land` fetches `origin` and merges `origin/main` into
  the land tree before it runs the gates, so the gated tree already
  holds the newest main (`coding-loop/FR-251`).
- After the gates, when main moved again and the merge is clean, it
  merges once more and reruns the gates on the new tree. `mix
  precommit`'s tree cache lets an unchanged step skip.
- It stops after two rounds with the existing fix message. A
  conflicting merge of `origin/main` is aborted and stops the command
  with the conflicting paths.
- It still prints the push command and never pushes.

## Non-Goals

- A landing queue or a push: `land-every-lane-through-one-queue`.
- A new `Ops.Gates` step (gate freeze, 2026-11-09).

## Capabilities

### New Capabilities
- `coding-loop`: `coding-loop/FR-251`, the landing tree holds the
  newest main before and after the gates.

### Modified Capabilities

## Impact

- `ops/lib/land.ex`, `ops/lib/mix/tasks/lagrange.land.ex`,
  `ops/test/land_test.exs`.
- Process only: no product user sees it.
