## Context

The loop takes a change's open tasks from `Lagrange.Loop.Tasks.pick/2`
and orders them at each task boundary with `Lagrange.Loop.Schedule.next/4`
(`coding-loop/FR-348`). `Schedule.ready/1` computes readiness among the
tasks still in the runner's open list. A task that parks leaves that
list, so the tasks after it read as ready and run. Under the default
`batch_rule: :affinity` a task depends on an earlier one only through an
`{after:}` marker, a number in its text, a shared path or an empty write
set; two tasks on different paths of one feature carry no edge, although
the later one usually builds on the earlier.

The agent of such a task finds the predecessor's work missing and closes
with `blocked: task X: ...`. The runner records the overflow outcome
`blocked`, parks the task and opens an ask. The park counts in the
`StreamCost` window (`coding-loop/FR-031`), three similar asks place
`change:<id>` (`coding-loop/FR-286`), and `Runner.hold_parked/3`
(`coding-loop/FR-363`) holds the whole change in the next loop while the
run waits. When X later converges, nothing withdraws or restarts the
waiting run, and none of the loop's holds lifts on its own.

`hold-work-only-for-its-own-cause-and-say-so` (approved, not landed)
adds the closing note's `blocked_on`/`blocked_ref`, confirms a
`dependency` cause when it names "an open task of the same change", and
leaves dependency parks out of the breaker window. It does not stop the
dispatch, does not detect a dependency the note does not declare, does
not touch the count of `coding-loop/FR-286`, and does not restart the
waiting task.

## Goals / Non-Goals

**Goals:**

- No turn starts on a task whose predecessor has not converged.
- A park on an undone task of the same change costs no ask, no breaker
  share and no alert.
- The predecessor's convergence restarts the tasks that waited on it.
- A hold the loop placed lifts at the first tick after its cause is gone.

**Non-Goals:** see proposal.md.

## Decisions

### D1. The default predecessor is the previous task

The person writes `tasks.md` in the order the work builds up, and the
lane protocol tells a coder to take tasks in order. So the predecessor of
a task is the task before it, across group headings. An author who knows
a task is independent marks it `{after: none}`; one that builds on a task
further back marks `{after: 1.2, 2.1}`, which replaces the default
predecessor. The edges `Schedule.depends?/2` infers (text number, shared
path, empty write set) are added, never removed, so `{after: none}` on a
task that shares a path still waits.

Considered: infer predecessors from the requirement ids two tasks name.
Not adopted: two tasks of one requirement are often independent, and an
inferred edge the author cannot see is the problem this change fixes.

### D2. Passed-over tasks

A task the picker skips for a person (`{person:}`, attended,
`coding-loop/FR-235`) or a resource (`{needs:}`, `coding-loop/FR-443`) is
passed over in the default chain: the next task's predecessor is the
task before the skipped one. Otherwise every change with a person step in
the middle would stop at it, which no loop does today. A task that does
need the person's step names it with `{after:}`, and then waits for its
tick.

### D3. Queued is not a park

A task that is not ready gets a `queued` event naming it and its open
predecessors, once per loop. `Tasks.pick/2` reports it as skipped with
the reason `queued after X, Y`, so `status` lists it under "Skipped:"
with that reason and `coding-loop/FR-248` withdraws an older waiting run
of it. No run row, park, ask or inbox item is written. `StreamCost`
already ignores skipped tasks.

### D4. A dependency park is withdrawn, not answered

When the closing note's `blocked` text names an open task of the same
change by number (the task id regex of `Lagrange.Loop.Tasks.Parser`), or
its `blocked_on: dependency` has a `blocked_ref` naming one, the runner
writes the park's `verdict` event with `cause: dependency` and
`cause_ref: X` without asking the model, and opens no ask. The task's
`after` set for the rest of the change gains X: `Schedule` reads the
latest dependency park of each task from the store. The run is then
withdrawn under `coding-loop/FR-248` with `withdrawn: queued after X`.
Its kept ref stays, as for any withdrawn run (`coding-loop/FR-374`), and
the next run of the task starts from the branch.

Considered: answer the waiting run by rule when X converges, so the same
coder session resumes. Not adopted now: an answer turn run inline would
block the watch until `hand-an-answer-back-to-the-watch` lands, and a
dependency run usually made no change worth resuming.

A named task that has converged, that the change does not hold, or that
is itself queued after the parked task (a cycle) leaves the park's cause
as the note gives it, so a person sees a real ask.

### D5. Re-queue at convergence and at the first tick

When a task converges, the runner reads the waiting and withdrawn runs of
its change whose dependency cause names it and puts their tasks back in
its open list, so `Schedule` takes them when their other predecessors
have converged. When the loop has ended, the watch's start rule sees an
approved change with a ready open task and starts it, as it starts any
open work. At its first tick after the deploy the watch withdraws each
waiting run whose ask begins `blocked: task X` or names X by number while
X is converged, and each one whose X is open, with the same reason.

### D6. Self-lifting loop holds

The watch reads the holds whose `by` is the loop at each tick:

- `change:<id>` placed by `coding-loop/FR-286`: its reason names the ask.
  The watch counts the runs of the change still waiting on that ask (the
  same comparison, ids and numbers aside). Under three, it lifts the hold
  and closes the alert.
- A park-share hold of `coding-loop/FR-031` (`breaker:<change>` or
  `stream:<name>`): the watch re-reads the same window with each park
  whose run has since converged or was withdrawn as queued counted as no
  park. At or under `park_ceiling` it lifts the hold, and the window
  starts afresh, as after a lift by command.

Each lift records `lifted_by: watch` and the `hold_lifted` row of
`coding-loop/FR-445` with the re-read value and the ceiling. A cost
ceiling breach and a hold a person or the orchestrator placed are never
lifted this way.

## Reuse record

- `Lagrange.Loop.Schedule.depends?/2` and `ready/1`: extended with the
  predecessor set; the inferred edges are kept.
- `Lagrange.Loop.Tasks.pick/2` and its skip reasons: adopted for
  `queued after`.
- `coding-loop/FR-248`'s withdrawal (`Lagrange.Loop.Inbox` withdraw
  path): adopted for the dependency runs and the backlog.
- `coding-loop/FR-442`'s `cause` and `cause_ref` on the park's `verdict`
  event: adopted; the text match is added in front of it.
- `Lagrange.Loop.StreamCost.judge/3`: adopted for the re-read; it takes a
  run-state reader.
- `Lagrange.Loop.Holds.lift/3` and the `hold_lifted` row from
  `coding-loop/FR-445`: adopted for every lift.
- `Lagrange.Loop.PlanCheck`: extended with the `{after:}` id check.
- An answer by rule (`Lagrange.Loop.BaseRule` style): considered and not
  adopted (D4).

## Risks / Trade-offs

- [A wrong number in a blocked text queues a task after an unrelated
  one] → The task runs when that task converges; the cycle check of D4
  and the converged check keep a real ask for the person.
- [Strict order is slower when an earlier task is long] → Only the tasks
  after it wait, and `{after: none}` opts out. The measured cost of the
  old order is 88 parked runs on one day.
- [The re-read window lifts a breaker the next park places again] → The
  window starts afresh at the lift, so the next placement needs a full
  window of new own parks.

## Migration Plan

No data migration. The first watch tick after the deploy withdraws the
backlog of dependency runs (D5) and re-reads the loop's holds (D6).
Rollback: the old runner ignores the `queued` events and the dependency
cause, and a withdrawn run stays withdrawn.

## Open questions

Decided 2026-11-15 by a person (standing permission 13): each
recommendation below is taken.

- Switch D4 from a withdrawal to an answer delivered by the watch once
  `hand-an-answer-back-to-the-watch` lands? Recommendation: no; keep the
  withdrawal until a measured dependency run shows a kept diff worth
  resuming.

## Evidence

MEASURED 2026-11-15 (orchestrator's report, Lagrange loop store): 125
converged runs; 67 runs waiting with the ask "blocked on an undone task
of the same change", 36 on overflow asks, 17 held because three runs of
a change wait on one ask, 1 on "base main moved"; the stream `gates` held
at an own park share of 0.4 against 0.3. RESHER loop store: 21 runs
waiting on undone tasks, 9 on overflow, 3 held, streams `core` and `V`
held at 1.0. MEASURED 2026-11-15 in this repository at `server/main` by
reading `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and
`schedule.ex`: `run_tasks/3` checks only the other changes' holds and
dependencies, and `Schedule.ready/1` reads readiness among the runner's
open list, which a parked task has left. Records:
`docs/agents/measurements.md`.

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206),
RESHER: 204 open changes with 6562 task lines; 4170 (64%) name a file path,
only 75 lines in tasks or proposals declare a dependency, 79% of task time
waits on a dependency and the longest chain is 18. MEASURED 2026-12-06 by
lane lgconveyor-1206 in this repository at `baca39ef6` (first lines of open
tasks in `openspec/changes/*/tasks.md`): 3515 open tasks, 420 with an
`{after: ...}` marker and 379 more naming a task by number. The declared
card that makes every edge explicit is the draft
`write-each-task-as-a-card` (`spec-process/FR-003`, `spec-process/FR-004`);
the file-level edges and batching are lane lgtaskpar-1206's.
