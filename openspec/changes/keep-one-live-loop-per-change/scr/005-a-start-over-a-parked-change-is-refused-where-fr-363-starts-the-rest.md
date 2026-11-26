# SCR-005: coding-loop/FR-293 refuses a start that coding-loop/FR-363 lets go on with its other changes

Status: accepted
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#2.1

Recommended: accept option A; a start leaves out each change a `waiting` loop holds, records it `held` as `coding-loop/FR-363` does, and starts the rest; only a change a `running` loop holds refuses the whole start.

<!-- Written by the agent that detected the problem (lane livefixrest-1125, task 2.1). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-293` (S1, S5) against `coding-loop/FR-363/S1`
Iterations affected: 1 (lane/livefixrest-1125, task 2.1, built and tested, not committed)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-293`:

> A start that finds a change already held SHALL record no loop and SHALL
> return a refusal naming the change and the loop that holds it, and, when
> that loop is `waiting`, its ask;

> #### Scenario: a second start of a live change is refused
> - **GIVEN** loop A live on change C
> - **WHEN** a second loop over C and D starts
> - **THEN** no second loop is recorded, the refusal names C and A, and D has no live loop

## Why the loop cannot satisfy it

`coding-loop/FR-363` is built on main (`answer-the-loops-repeated-asks-by-rule`,
task 1.2 ticked; `openspec/changes/answer-the-loops-repeated-asks-by-rule/specs/coding-loop/spec.md:21`):

> A run of a change SHALL not start a session on a task that has a waiting run
> of the same change; it SHALL hold the change with the reason "waits on RUN"
> and go on with other changes.

> #### Scenario: a restart meets a parked task {#coding-loop/FR-363/S1}
> - **GIVEN** change X whose task 2.1 has a waiting run R with an overflow ask
> - **WHEN** a new loop run that includes X starts
> - **THEN** no session starts on X, the run records X as held waiting on R, and the other changes of the run proceed

A waiting run R belongs to a `waiting` loop, which is live under
`coding-loop/FR-293` and keeps its key. So a run over X and Y is refused
whole by FR-293/S1 and S5, and Y gets no loop, where FR-363/S1 makes it
proceed. Built as written, task 2.1 turns
`packages/lagrange_loop/test/lagrange/loop/parked_task_hold_test.exs`
(FR-363/S1) red: the restart returns `{:refused, ["change x is held by
loop ... (running)"]}`. The lane's 2.1 build is green on its own six
scenarios and on its three injected faults; its diff is kept outside the
repository, as the patch keep-one-2.1-blocked-on-fr363.patch in the lane's
work directory on the host that ran it.

The same build also shows the fixture cost of FR-293, which the design does
not name: 18 more tests of `packages/lagrange_loop` create two live loops of
one change, or tick and then `run` without the tick's loop, and are refused
at their setup (same_ask, watch_orphan "orphaned twice" and "three times",
orphaned_in_progress, inbox_same_ask, withdraw, loop_health, watch_refusal,
parked_task_hold FR-363/S2, line FR-038/S1 to S3, line_affinity FR-349/S4).
Each needs its fixture rewritten (a `Test-Rewrite:` trailer), not its
assertion.

## Fault layer

Spec

## Proposed replacement

Option A (recommended), `coding-loop/FR-293`:

> A start that finds a change held by a `running` loop SHALL record no
> loop and SHALL return a refusal naming the change and the loop that
> holds it. A start that finds a change held by a `waiting` loop SHALL
> leave that change out and record it held with the reason "waits on RUN"
> (`coding-loop/FR-363`), and SHALL start the rest; when no change is
> left, it SHALL record no loop and SHALL return a refusal naming the
> change, the waiting loop and its ask.

S1 keeps its text (A is running). S5 keeps its text (the run is over C
alone). FR-363/S1 keeps its text.

Option B: keep FR-293 as written, and `keep-one-live-loop-per-change`
adds a MODIFIED `coding-loop/FR-363` whose S1 is refused whole, naming X's
loop and R's ask.

## Behavior change?

**YES**

Option A: a person's restart of a line in which one change is parked
starts the other changes, as on main today. Option B: it is refused until
the parked change is answered or withdrawn.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: unchanged (option A); a row for the MODIFIED FR-363/S1 (option B)
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-293`; option B also FR-363)
- [ ] design.md (D1, D2: the start's take of keys skips changes a waiting loop holds)
- [ ] tasks.md (2.1: name the fixture rewrites and the FR-363 tests in its verify step)

## Alternatives considered

- Settle the waiting loop at the start. Rejected: X's run still waits, so its loop is live and keeps X under FR-293's own rule.
- Option B. Not recommended: by the user rule, a person's restart should not fail over one parked change when the others can go on, and FR-363 landed to make exactly that restart useful.

## Decision

By: person
Date: 2026-11-25
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("accept the recommended"). A person's restart of a line with one parked change starts the other changes, as on main; a change a running loop holds still refuses the start. Built on lane/livefix3-1125 ahead of this decision.
