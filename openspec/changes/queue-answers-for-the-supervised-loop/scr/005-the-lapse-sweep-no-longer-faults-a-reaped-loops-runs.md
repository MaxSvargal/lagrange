# SCR-005: design D4 requeues a delivery in a lapse sweep that, since keep-one SCR-003, faults no run

Status: accepted
Covers: openspec/changes/queue-answers-for-the-supervised-loop/tasks.md#3.3

Recommended: accept; move the requeue of a reaped delivery from the lapse sweep of `coding-loop/FR-301` into the reap pass of `coding-loop/FR-381`, which now decides every running run of a reaped loop, and name the loop's event `orphaned` in `coding-loop/FR-296/S1`.

<!-- Written by the agent that detected the problem (lane livefixrest-1125, while building keep-one-live-loop-per-change). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-296` (its reap sentence and S1), design D4
Iterations affected: 0 (read before any task of this change was built)
Cost to date on this criterion: $0.00

## Current text

design.md, D4:

> The lapse sweep of `coding-loop/FR-301` faults a reaped loop's running
> runs with `owner died`. This change adds one rule there: a running run
> whose last event is the delivery of an answer and whose `deliveries` is
> below 3 gets `requeue` instead.

specs/coding-loop/spec.md, `coding-loop/FR-296/S1`:

> **THEN** the loop is finished `failed` with a `reaped` event, R's diff is under its ref, R is `answered` again, ...

## Why the loop cannot satisfy it

SCR-003 of `keep-one-live-loop-per-change` was accepted on 2026-11-25
(`openspec/changes/keep-one-live-loop-per-change/scr/003-reaping-faults-the-run-that-fr-381-resumes.md`).
Its accepted text of `coding-loop/FR-301` reaps a loop by finishing it
`failed` with an `orphaned` event naming the holder, the last renewal and
`lease lapsed`, and keeps and faults no run itself. The running runs are
left to `Lagrange.Loop.Reap` (`coding-loop/FR-381`), which keeps a run's
diff under its ref and parks it on the orphan ask only when its loop has
an `orphaned` event
(`packages/lagrange_loop/lib/lagrange/loop/reap.ex:157-176`), and faults
the rest. So:

- the sweep D4 extends faults no run any more, and a rule added there
  never sees the delivering run;
- the event kind `reaped` that S1 names for the loop is the run event of
  `coding-loop/FR-381` (`reap.ex:104`); a lapsed loop now records
  `orphaned`.

Built as written, D4's requeue would be dead code, and the delivering run
would be parked on the orphan ask or faulted by FR-381's pass instead of
going back to `answered`.

## Fault layer

Design and spec

## Proposed replacement

design.md, D4:

> The reap pass of `coding-loop/FR-381` (`Lagrange.Loop.Reap`) decides
> each running run of a loop the lapse sweep of `coding-loop/FR-301`
> reaped: it keeps the run's diff under its ref and parks it on the
> orphan ask, or faults it. This change adds one rule to that pass, ahead
> of both: a running run whose last event is the delivery of an answer
> and whose `deliveries` is below 3 keeps its diff under its ref and gets
> `requeue` instead.

`coding-loop/FR-296`, the reap sentence:

> When the watch reaps a loop (`coding-loop/FR-301`), the reap pass of
> `coding-loop/FR-381` SHALL put each run of it that was delivering an
> answer back to `answered`, once per answer, with its diff kept under
> its ref, instead of parking or faulting it.

`coding-loop/FR-296/S1`, THEN:

> the loop is finished `failed` with an `orphaned` event naming `lease lapsed`, R's diff is under its ref, R is `answered` again, the next tick delivers it once, C has at most one live loop after every tick, and the tokens stay under the scenario's bound

## Behavior change?

**NO**

The outcome the change promises is the same (a reaped delivery goes back
to `answered` once); only the place of the rule and the loop's event kind
move to match the accepted `coding-loop/FR-301`.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: unchanged
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-296`: the reap sentence and S1)
- [ ] design.md (D4)
- [ ] proposal.md: unchanged (it says "the lease lapse ... reaps a loop, the answer it was delivering goes back to `answered`", which still holds)
- [ ] tasks.md (3.3: "red until the requeue is in the reap pass of `coding-loop/FR-381`")

## Alternatives considered

- Keep the requeue in the lapse sweep and let the sweep fault runs again. Rejected: it reverses the accepted SCR-003 and would fault a run FR-381 keeps and resumes.
- Requeue in the watch's orphan answer (`rule:orphaned`) after FR-381 parked the run. Rejected: the run would first sit on the orphan ask for a tick, and its delivery count would be read from a run that was parked rather than requeued.

## Decision

By: person
Date: 2026-11-25
Rationale: as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("accept the recommended"). The requeue moves into the reap pass of `coding-loop/FR-381`, and `coding-loop/FR-296/S1` names the loop's `orphaned` event, matching the accepted `coding-loop/FR-301`.
