## Why

On 2026-11-06 two orchestrators drove lanes into one Lagrange checkout.
Landing showed two costs:

- **Landings race.** Each orchestrator landed its own lanes by the steps
  of `lagrange-reviewer/references/landing.md`. The compare-and-swap of
  `coding-loop/FR-032` keeps a race from losing a commit, but the loser
  rebases and reruns its whole finish gate, and two finish gates run at
  once on a machine already at its limit. Nothing says who lands next.
- **Archiving is a separate, forgotten step.** A change whose last task
  landed stays open until someone runs the archive, so the roadmap shows
  it as in progress and its delta is not in the living spec the next
  change reads.

## What Changes

- **One landing queue per repository (`coding-loop/FR-155`).** `mix
  gatehouse.land enqueue` adds a lane's branch to a queue under the
  repository's common git directory, which every worktree and every
  orchestrator on the machine sees. One lander at a time, held by a lock
  with stale recovery, lands the entries first in, first out by the
  steps of `coding-loop/FR-032` and the lane landing, taking its heavy
  run through `testing/FR-935`. A lane or an orchestrator only enqueues; `mix gatehouse.land run` starts the lander
  or returns at once when one is running. A returned entry's findings go
  to the lane's report (`coding-loop/FR-153`). The loop runner lands
  through the same queue.
- **Archive on landing (`coding-loop/FR-157`).** When every task of the
  entry's change is ticked, the lander archives the change on the lane's
  branch before the rebase, so one merge carries code and archive. A
  `critical` change lands its code and waits for the person's accept
  before its archive. `mix gatehouse.land --archive-done` sweeps open
  changes that qualify.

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
- Drafting a spec split when an archive crosses a ceiling.

## Metric

- Finish gates run in parallel on one repository: up to 2 observed on
  2026-11-06; target 1.
- Changes with every task ticked and code on the base but not archived:
  counted by `mix gatehouse.land --archive-done --dry-run`; target 0
  after each sweep.

## Risks and decided questions

- **Q1. Archive autonomy by blast radius.** Decided (orchestrator,
  2026-11-06): `contained` and `coupled` changes archive on landing;
  `critical` waits for the person's accept in the review record
  (`coding-loop/FR-043`), and the sweep archives it after.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-155` and `FR-157`.

## Impact

- `packages/gatehouse_openspec`: new `Gatehouse.OpenSpec.Land` (queue,
  lander lock, steps, archive, sweep) and `mix gatehouse.land`.
- The loop runner's landing (`review-and-land-a-finished-change`) calls
  the queue.
- Skills: `lagrange-reviewer/references/landing.md` becomes the lander's
  steps; `lagrange-orchestrator/references/lanes.md` enqueues instead of
  landing.

## Consumers

- RESHER and Axonn orchestrators land by the same reference today.
  Cost: one mix task. Escape hatch: the steps of
  `landing.md` stay runnable by hand while no lander holds the lock.
