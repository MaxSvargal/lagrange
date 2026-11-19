# SCR-001: coding-loop/FR-504 leaves a parked run on an operator task in the inbox

Status: accepted

Recommended: accept; a waiting or stalled run whose task now carries an `{operator: ...}` marker is withdrawn with the reason `operator task`, the same pass and the same withdrawal as a ticked task.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: missing scenario
Criterion: `coding-loop/FR-504`
Iterations affected: 0 (found while drafting on `lane/loop-machinery-1119`, 2026-11-19)
Cost to date on this criterion: $0.00

## Current text

> the loop SHALL also withdraw each `waiting` or `stalled` run whose task
> the base's `tasks.md` marks done, with the reason `task done on BASE`,
> and each one whose change directory the base no longer holds

## Why the loop cannot satisfy it

The text can be coded, but it leaves one case of the dev server's
2026-11-19 inbox in place: runs whose task was marked `{operator: ...}`
after they parked. `Lagrange.Loop.Inbox.withdraw/2`
(`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:300`) withdraws a
run only when `Tasks.pick/2` lists its task among the skipped ones, and
`Tasks.pick/2` drops operator-marked and ticked tasks before it builds
the skip list (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:61`). `coding-loop/FR-248` speaks of a task that
is open and skipped, which an operator task is, but the code reads it as
not open. `coding-loop/FR-504` closes the ticked case and the gone-change
case, and says nothing of the operator case, so task 1.2 would ship
without it and those asks would stay until `coding-loop/FR-505` expires
them.

## Fault layer

Spec

The requirement lists the closed states of a task as done and gone; a
task handed to the operator is closed to the loop too.

## Proposed replacement

> the loop SHALL also withdraw each `waiting` or `stalled` run whose task
> the base's `tasks.md` marks done, with the reason `task done on BASE`,
> each one whose task the base's `tasks.md` marks `{operator: ...}`, with
> the reason `operator task`, and each one whose change directory the
> base no longer holds

and one added scenario:

> #### Scenario: an operator task {#coding-loop/FR-504/S4}
> - **GIVEN** a waiting run of change C task 2.1, and the base's `tasks.md` of C with 2.1 open and marked `{operator: run the converge}`
> - **WHEN** the watch ticks
> - **THEN** the run is `withdrawn` with the reason `operator task` and leaves the inbox, and a second tick withdraws nothing

## Behavior change?

**YES**

A parked run on an operator task leaves the inbox at the next tick
instead of waiting for its expiry. Nothing else changes: S1 to S3 read
the same.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (person): add the row `id: coding-loop/FR-504/S4`,
  `test: test/lagrange/loop/withdraw_closed_test.exs`,
  `app: lagrange_loop`; the existing rows stand
- [x] specs/coding-loop/spec.md (the replacement text in
  `coding-loop/FR-504` and the scenario S4)
- [x] design.md (D2 names the operator reason)
- [x] tasks.md (1.2 covers `S1` to `S4`; its Oracle adds: reading the
  marker from the worktree instead of the base fails S4)
- [ ] tests: S4 in `withdraw_closed_test.exs` (task 1.2, not yet done)

## Alternatives considered

- Change `coding-loop/FR-248` so the picker lists operator tasks as
  skipped. Rejected: `FR-248` is living text whose words already fit; the
  code's reading is the fault, and `FR-504`'s pass is where closed tasks
  are withdrawn now.
- Leave the runs to expire by `coding-loop/FR-505`. Rejected: an operator
  task is often a person's next step, and a stale ask beside it says the
  loop still wants an answer.

## Decision

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-19
Rationale: accepted as proposed; an operator task is closed to the loop as a ticked one is, so its parked run leaves the inbox at the next tick instead of waiting for the expiry of `coding-loop/FR-505`. Blast radius contained; S1 to S3 unchanged.
