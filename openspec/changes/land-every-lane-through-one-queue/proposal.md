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

## Amendment 2026-11-18 (rules and gates review)

Closes rules review C7: F9 and the landing half of F17. Every shipped
landing skill (`lagrange-lane-protocol/SKILL.md:79`,
`lagrange-orchestrator/references/tools.md:105` and `lanes.md:83`,
`lagrange-reviewer/SKILL.md:38` and `references/landing.md:46`) tells an
orchestrator to run `mix lagrange.land`, a task that lives only in
Lagrange's private `ops/` (`ops/lib/mix/tasks/lagrange.land.ex`,
`Ops.Land`, `Ops.Land.Plan`, `Ops.Land.Batch`). A product has no such
command, and the packaged steward shells it anyway
(`lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:114`). The
command also lands beside the queue, not on it, and sets
`GATEHOUSE_ACTOR=orchestrator` (`ops/lib/land.ex:99`), which today reads
as a person, so its merges pass the read-only rule unseen.

Added:

- **The landing command is a package task on the one queue**
  (`coding-loop/FR-535`). `Ops.Land`, `Ops.Land.Plan` and
  `Ops.Land.Batch` move into `lagrange_loop`, folded with
  `Lagrange.Loop.Land`, as `mix lagrange.land`. Each invocation enqueues
  on the `mix gatehouse.land` queue and lands under its one lander lock.
  A product's steps before the gate (Lagrange's loop rehearsal) come
  from a `land:` section, not from code.
- **A landing merges only what the authorship predicate passes**
  (`coding-loop/FR-536`). The lander asks
  `verification/FR-1310` before each merge, runs as the bound actor, and
  never resolves a conflict on a protected path.
- **A skill names only packaged commands** (`coding-loop/FR-537`).
  The five skill lines then name a command every product has.
- **The landing follows the base's own remote**
  (`coding-loop/FR-249` and `coding-loop/FR-251` modified): REMOTE is
  the remote the base's upstream names, not a fixed `origin`.

Deleted: `ops/lib/land.ex`, `ops/lib/land_batch.ex`,
`ops/lib/land_plan.ex`, `ops/lib/land_queue.ex`,
`ops/lib/mix/tasks/lagrange.land.ex`, the direct call of
`Ops.LoopRehearsal` from the landing, and the `GATEHOUSE_ACTOR` value
the landing sets. Their tests move from `ops/test/land*_test.exs` into
`lagrange_loop`.

The FR-1003 text of `guard-an-agents-writes-from-the-readonly-setting`
names `mix lagrange.land`; it is left as it is, since every product now
has that command.

New dependencies: `guard-an-agents-writes-from-the-readonly-setting`
(the authorship predicate), `queue-heavy-runs-and-wait-on-them-by-id`
(the heavy-run admission the landing's gate run takes; it does not depend on
`admit-every-gate-run-through-one-seat`, which itself depends on the ladder
and so, through `block-the-next-landing-on-a-red-full-run`, on this change), and
`land-a-batch-in-one-command` (the plan and batch code this moves; its
open tasks 5.1 and 5.2 land first, so the move does not happen under an
open task).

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

- `coding-loop`: adds `coding-loop/FR-155`, `FR-157`, `FR-535`, `FR-536` and
  `FR-537`; modifies `coding-loop/FR-249` and `coding-loop/FR-251`.

## Impact

- `packages/gatehouse_openspec`: new `Gatehouse.OpenSpec.Land` (queue,
  lander lock, steps, archive, sweep) and `mix gatehouse.land`.
- The loop runner's landing (`review-and-land-a-finished-change`) calls
  the queue.
- Skills: `lagrange-reviewer/references/landing.md` becomes the lander's
  steps; `lagrange-orchestrator/references/lanes.md` enqueues instead of
  landing.
- Amendment: `packages/lagrange_loop` gains `mix lagrange.land` with
  `Lagrange.Loop.Land.Plan` and `Lagrange.Loop.Land.Batch`, and a `land:`
  settings section; `ops/lib/land*.ex` and the ops task are deleted; the
  five landing skill lines and a plugin test of skill commands.

## Consumers

- RESHER and Axonn orchestrators land by the same reference today.
  Cost: one mix task. Escape hatch: the steps of
  `landing.md` stay runnable by hand while no lander holds the lock.
