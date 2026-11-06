## Context

The loop records every turn's tokens, model and role (`coding-loop/FR-022`),
rolls up task figures per tier over the last 20 tasks (`coding-loop/FR-034`),
paces a week against a calibrated allowance (`coding-loop/FR-060` to
`FR-064`) and steps a radius's model along a person's list when the week
runs hot (`coding-loop/FR-065`). With one subscription that was enough: there
was one provider, and the only choice was the model. A team host grants a
project a pool of providers across kinds (the sibling draft
`schedule-coder-turns-across-credentials` on `lane/team-loop`), so for one
kind of work there are now several arms that differ in price and in how
often the reviewer sends their work back. This change picks among them
from the loop's own record.

## Goals / Non-Goals

Goals: measure each arm on the work it did, in a unit that charges for
rework; pick the arm for each session start by a rule a person can replay
from run events; show the figures the rule used. Non-Goals are in the
proposal.

## Decided

- **The cost unit is weighted tokens for every provider kind.** Decided
  2026-11-06 by the orchestrator: every arm's cost is in weighted tokens
  (`coding-loop/FR-060`), and an `api` arm also shows dollars beside it
  (D2). Reason: one unit across kinds that needs no calibration, with
  the real price visible where one exists.
- **Exploration share 0.1 and margin 0.10 stay.** Decided 2026-11-06 by
  the orchestrator: the defaults of `route: [explore_share:, margin:]`
  are 0.1 and 0.10 (D3). Reason: they are starting values a person can
  change, and no measurement argues for others yet.
- **The order on the scheduler is declared.** Decided 2026-11-06 by the
  orchestrator: `depends_on` lists
  `schedule-coder-turns-across-credentials`. Reason: routing reads that
  change's provider kinds and placement, so it cannot land first.

## Decisions

### D1. Accepted tasks, not closed tasks, are the denominator

`coding-loop/FR-034` divides spend by closed tasks. A task ticked by an arm
whose change the reviewer later blocks counts as closed, and the repair turn
lands on whichever arm takes it, so a careless arm looks cheap and the arm
that repairs looks dear. Here a task counts only when its change lands, and
the arm is charged for the repair turns after a blocking finding on files it
last committed. A parked task is charged and not accepted. A task waits out
of the window until its change finishes, which delays the signal by one
review round (about a change's length) and is the price of not rewarding
work that fails review.

### D2. Weighted tokens for every kind, dollars beside for `api`

Two arms are comparable only in one unit. Weighted tokens
(`coding-loop/FR-060`) exist for every turn that reports usage, on every
kind, from the first turn. Percent of a provider's weekly allowance was
the alternative: it exists only once the ledger has calibrated the
provider (`coding-loop/FR-061`), so a cell would change units as
calibrations came and went, and two plans' percents are not the same
scarce thing either. An `api` arm has a real price, so the table shows
its dollars, from the response usage and the price list, beside its
weighted tokens; the choice reads weighted tokens only, so a price list
change never moves a start. An arm whose window holds a turn of usage
`:not_reported` (a kind that reports none) has no cost: it is explored
and never preferred by measurement. The table names the unit.

### D3. Deterministic choice with a fixed exploration cadence

A bandit with random draws converges faster in theory, but its choices
cannot be replayed from events, and a person reading why a turn ran on an
arm would see a draw. The rule here is a counter: every `ceil(1 / share)`th
start of a cell goes to the least-sampled eligible arm, the rest to the
preferred measured arm, which changes only past a margin. The margin stops
two arms within noise of each other from alternating each start, which
would split the cache warmth and the samples. `critical` never explores:
an untried arm on a change that touches money or tenancy is the wrong place
to learn.

### D4. Classes from the task line, computed before the start

A class has to be known before the session runs, so it is read from the
line alone. The three defaults split the work the reviewer grades
differently: a `{no-behavior:` task (docs, config, gate runs), a task that
names a scenario id (code against a spec), and the rest. A product with a
sharper split supplies a module; more classes cost more samples before any
arm is measured, so the default stays at three.

### D5. Routing owns the model knob for routed roles

`coding-loop/FR-065` steps a radius's model on a hot week and
`coding-loop/FR-063` step 2 picks a cheaper model for `contained`. Both
would fight the router: it would measure arm B as preferred and the
controller would move the radius off it. With routing on, the router
decides the model for coder and planner sessions, and the over-pace signal
reaches it as eligibility (an over-pace provider's arms step aside for
`contained` and `coupled`). Lanes, start order and the other knobs stay
with the controller.

## Alternatives rejected

- **Extend `coding-loop/FR-034` in place.** Its tier is keyed by model and
  counts closed tasks; changing its key and denominator would change every
  figure a person reads today. The new table sits beside it and reuses its
  first-pass definition.
- **Thompson sampling or UCB.** Rejected by D3: no replay, and a
  draw is not an explanation.
- **Cost in dollars as the choice's unit.** Subscription providers have
  no per-turn price, and the API's price list changes; an `api` arm shows
  dollars beside its weighted tokens instead (D2).

## Enforcement

- `Lagrange.Loop.Route.choose/2` is a pure function of the run events
  before the start and the eligible arms; `coding-loop/FR-173/S6` replays a
  recorded day and compares every choice.
- The run event of each start carries the step and the figures, and
  `coding-loop/FR-174/S2` asserts they equal the table at that moment, so
  the explanation and the table cannot drift.
- `Lagrange.Loop.Tune` refuses a model step for a routed role
  (`coding-loop/FR-173/S7`).

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `coding-loop/FR-034` tier figures in `Lagrange.Loop.Status.metrics/1` | Reused: first-pass and repairs come from the same functions; the new table is one more view of the same rollup (`coding-loop/FR-069`). |
| Weekly ledger (`coding-loop/FR-060`) | Reused: its weighted tokens are the cost unit, per provider through `share-one-capacity-ledger-across-a-hosts-loops`. |
| Pace (`coding-loop/FR-062`) | Reused as eligibility, not recomputed. |
| Placement from `schedule-coder-turns-across-credentials` | Reused as the eligible set and its order. |
| `Lagrange.Loop.Tune` (`coding-loop/FR-065`, planned by `pace-the-loop-to-a-weekly-budget-and-tune-it-live`) | Extended with one guard. |
| Reviewer findings (`coding-loop/FR-019`) | Reused; attribution by the last committer of the finding's file uses the worktree's git log. |

## Risks / Trade-offs

- Sparse cells: a radius with few changes may never measure two arms, so
  the table stays on placement order. The status row shows the samples, so
  a person sees it.
- Attribution by last committer charges a repair to the arm that last
  touched a file, which can be a later arm that only moved a line. It is
  a heuristic, written in the table's help.
- Windows of finished tasks lag the work by one review round (D1).
- The router depends on two drafts not on this tree; until they land,
  every arm list has one element and the router is a no-op with a table.

## Migration Plan

No switch is needed. `route: [enabled:]` defaults to true, and with one
arm the choice is always `placement`, so no
behaviour changes on a single-subscription product.

## Open Questions

None. The cost unit and the starting values are decided above.
