# SCR-001: the console cannot count landed tasks from git history

Status: accepted

Recommended: accept option (a); landing appends one `task_landed` event
per task it lands, and the metrics count landed tasks from those events.

## Trigger

Signature: spec gap
Criterion: `monitoring-console/FR-011`; `verification/FR-1353`, `FR-1354`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

`monitoring-console/FR-011`: "the lead time from approval to landing,
median and 90th percentile, and the tasks landed per day ... the tokens
per landed task by model per day ... It SHALL list the changes with a
landed task in the range".

`verification/FR-1354`: "each model's tokens over the window's landed
tasks of `verification/FR-1132`", where landed tasks come from the git
history of main.

## Why the loop cannot satisfy it

The console reads the forwarded event log, not a checkout. With no git
history of main it has no landed task, so lead time, tasks landed per
day, tokens per landed task, the returns, questions, SCRs and rewritten
tasks per change, and the per-change table all read `not collected`
(task 3.1 hand-back). The loop's `loop_outcome` event marks a task
converged in its lane, not landed on main: 724 converged outcomes on
the loop host on 2026-11-19 against far fewer landings.

## Fault layer

Spec

## Proposed replacement

(a) Landing (`mix lagrange.land` and the loop runner's land step)
appends one `task_landed` event per task it lands on main, carrying the
repository, change, task, the landed commit and the change's approval
time; `Gatehouse.OpenSpec.Metrics` takes landed tasks from these events
when they are present and from the git history otherwise, and the
Delivery page reads them.

(b) Forward a digest of main's history to the console.

## Behavior change?

**YES**

Landing writes one more event kind; the Delivery page shows the landed
figures it now reads `not collected`.

## Blast radius

contained
Capabilities affected: verification, monitoring-console

## Downstream regeneration required

- [x] tasks.md, task 3.2
- [ ] landing appends `task_landed`; metrics and the Delivery page read it

## Alternatives considered

- Count `loop_outcome` `converged`: rejected, a converged task can be
  sent back by the reviewer or the train and never land.
- (b): rejected, a second feed for what one event says.

## Decision

Accepted, option (a).

By: person (orchestrator, standing permission 12)
Date: 2026-11-19
Rationale: contained blast radius; landed tasks as events keep the delivery figures derivable from one record.
