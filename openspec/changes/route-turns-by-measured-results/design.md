## Context

The loop records every turn's tokens, model and role (`coding-loop/FR-022`),
rolls up task figures per tier over the last 20 tasks (`coding-loop/FR-034`),
paces a week against a calibrated allowance (`coding-loop/FR-060` to
`FR-064`) and steps a radius's model along a person's list when the week
runs hot (`coding-loop/FR-065`). With one subscription that was enough: there
was one provider, and the only choice was the model. A team host grants a
project a pool of credentials across harnesses (the sibling draft
`schedule-coder-turns-across-credentials` on `lane/team-loop`), so for one
kind of work there are now several arms that differ in price and in how
often the reviewer sends their work back. This change picks among them
from the loop's own record.

## Goals / Non-Goals

Goals: measure each arm on the work it did, in a unit that charges for
rework; pick the arm for each session start by a rule a person can replay
from run events; show the figures the rule used. Non-Goals are in the
proposal.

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

### D2. The cost unit follows calibration

Two arms on different credentials are comparable only in a unit that means
the same scarce thing. Percent of the credential's weekly allowance is that
unit when the shared ledger has calibrated both (`coding-loop/FR-061` per
credential). Before that, weighted tokens (`coding-loop/FR-060`) are the
fallback: they compare arms on one provider well and arms across providers
only as well as the class weights match each provider's price list. The
table always names the unit, so a person can see when a comparison is the
weaker kind.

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
reaches it as eligibility (an over-pace credential's arms step aside for
`contained` and `coupled`). Lanes, start order and the other knobs stay
with the controller.

## Alternatives rejected

- **Extend `coding-loop/FR-034` in place.** Its tier is keyed by model and
  counts closed tasks; changing its key and denominator would change every
  figure a person reads today. The new table sits beside it and reuses its
  first-pass definition.
- **Thompson sampling or UCB.** Rejected by D3: no replay, and a
  draw is not an explanation.
- **Cost in dollars.** Subscription credentials have no per-turn price,
  and the harness's API estimate changes with the price list.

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
| Weekly ledger and calibration (`coding-loop/FR-060`, `FR-061`) | Reused as the cost unit; per credential through the sibling ledger. |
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

- Exploration share 0.1 and margin 0.10 are starting values, not measured.
  The owner may prefer a lower share for small teams.
- Whether the cost unit should be dollars for API-key credentials, which
  do have a price, rather than weighted tokens.
