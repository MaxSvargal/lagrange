## Why

On 2026-11-06 two orchestrators drove lanes into one Lagrange checkout.
Landing showed a cost:

- **Landings race.** Each orchestrator landed its own lanes by the steps
  of `lagrange-reviewer/references/landing.md`. The compare-and-swap of
  `coding-loop/FR-032` keeps a race from losing a commit, but the loser
  rebases and reruns its whole finish gate, and two finish gates run at
  once on a machine already at its limit. Nothing says who lands next.

## What Changes

- **One landing queue per repository (`coding-loop/FR-155`).** `mix
  gatehouse.land enqueue` adds a lane's branch to a queue under the
  repository's common git directory, which every worktree and every
  orchestrator on the machine sees. One lander at a time, held by a lock
  with stale recovery, lands the entries first in, first out by the
  steps of `coding-loop/FR-032` and the lane landing, taking its heavy
  run through `testing/FR-935`. A lane or an orchestrator only enqueues; `mix gatehouse.land run` starts the lander
  or returns at once when one is running. A failed
  entry is logged and skipped until its head changes
  (`coding-loop/FR-10394`). The loop runner lands through the same queue.

SCR-002 (2026-12-30) withdrew archiving on landing, the move of
`mix lagrange.land` into a package and the check of authorship in the
lander.

## Non-Goals

- Upstream and push. `mix lagrange.land` merges a moved `origin/main`
  (`coding-loop/FR-251`) and `mix gatehouse.push` pushes `main`
  (`verification/FR-1166`); the lander lands to the local base only.
- A push fast path. `pre-push` runs only `mix openspec.check` (and
  `mix precommit` for `main`), and the loop host proves `main` after it
  lands (`deployment/FR-258`).
- Landing across machines. The queue is per repository on one machine.
- Changing the landing's steps. The lander runs the steps
  `landing.md` names; this change decides who runs them and when.

## Metric

- Finish gates run in parallel on one repository: up to 2 observed on
  2026-11-06; target 1.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-155`.

## Impact

- `packages/gatehouse_openspec`: new `Gatehouse.OpenSpec.Land` (queue,
  lander lock, steps) and `mix gatehouse.land`.
- `packages/lagrange_loop`: the runner's landing
  (`review-and-land-a-finished-change`) calls the queue.

## Consumers

- RESHER and Axonn orchestrators land by the same reference today.
  Cost: one mix task. Escape hatch: the steps of
  `landing.md` stay runnable by hand while no lander holds the lock.
