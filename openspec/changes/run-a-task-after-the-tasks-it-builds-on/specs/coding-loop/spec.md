## ADDED Requirements

### Requirement: `coding-loop/FR-465` - a task runs only after the tasks it builds on converged

The runner and the watch SHALL start a run of a task only when each of
its predecessors has converged, its line ticked on the loop branch or on
the base. A task's predecessors SHALL be the task before it in `tasks.md`
order, replaced by the ids its `{after: ID, ...}` marker names and
removed by `{after: none}`, together with the earlier tasks
`coding-loop/FR-348` makes it depend on, which no marker removes. A task
the picker skips for a person or a resource (`coding-loop/FR-235`,
`coding-loop/FR-443`) SHALL be passed over in the default chain, so the
task after it takes the task before it as its predecessor; a task whose
`{after:}` names the skipped task SHALL wait for its tick. A task with a
predecessor that has not converged SHALL be `queued`: the runner SHALL
record one `queued` event per loop naming the task and those
predecessors, `mix lagrange.loop status` SHALL list it as skipped with the
reason `queued after ID, ...`, and no run row, park, ask or inbox item
SHALL be written for it. The loop SHALL refuse to start a change whose
`{after:}` marker names an id its `tasks.md` does not hold, naming the
task and the id, before any coder turn.

#### Scenario: a parked task holds the tasks after it {#coding-loop/FR-465/S1}
- **GIVEN** `batch_rule: :affinity` and a change with tasks 1.1, 1.2 and 1.3 on disjoint paths with no marker, and 1.1's turn parks with an ask
- **WHEN** the loop runs the change
- **THEN** no run of 1.2 or 1.3 starts, the loop records `queued` events naming 1.2 after 1.1 and 1.3 after 1.2, `status` lists `1.2: queued after 1.1`, and the store holds one run of the change

#### Scenario: an independent task opts out {#coding-loop/FR-465/S2}
- **GIVEN** the change of S1 with 1.3 marked `{after: none}`, and 1.1's turn parks
- **WHEN** the loop runs the change
- **THEN** 1.3's run starts and converges, and 1.2 is queued after 1.1 with no run

#### Scenario: a marker replaces the default predecessor {#coding-loop/FR-465/S3}
- **GIVEN** the change of S1 with 1.3 marked `{after: 1.1}`, 1.1 converging and 1.2's turn parking
- **WHEN** the loop runs the change
- **THEN** 1.3's run starts after 1.1 converged and converges while 1.2 waits

#### Scenario: a person's task is passed over unless named {#coding-loop/FR-465/S4}
- **GIVEN** tasks 1.1, 1.2 marked `{person: owner}` and 1.3, with 1.1 converging
- **WHEN** the loop runs the change, and again with 1.3 marked `{after: 1.2}`
- **THEN** in the first run 1.3 starts after 1.1, and in the second 1.3 is queued after 1.2 with no run

#### Scenario: a marker naming no task is refused {#coding-loop/FR-465/S5}
- **GIVEN** a change whose task 1.3 is marked `{after: 4.1}` and whose `tasks.md` holds no task 4.1
- **WHEN** a person runs the change
- **THEN** the loop refuses naming task 1.3 and `4.1`, and no coder turn runs

### Requirement: `coding-loop/FR-466` - a park on an open task of the same change is a dependency wait

When a task's turn parks and its closing note's `blocked` text names by
number an open task of the same change, or its `blocked_on` is
`dependency` with a `blocked_ref` naming one, the runner SHALL record
the park's cause as `dependency` with that task as `cause_ref`
(`coding-loop/FR-442`) whatever `blocked_on` the note gives, and SHALL
raise no ask and open no inbox item for it. The task SHALL be queued
after the named task for the rest of the change, as if its `{after:}`
marker named it too (`coding-loop/FR-465`), and its run SHALL be
withdrawn as `coding-loop/FR-248` withdraws a run the picker skips, with
the reason `queued after ID`. Such a park SHALL take no place in the
window of `coding-loop/FR-031` and SHALL NOT count among the runs waiting
on the same ask of `coding-loop/FR-286`. A named task that has converged,
that the change does not hold, or that is queued after the parked task
SHALL leave the park's cause and its ask as the note gives them.

#### Scenario: a blocked text naming an open task {#coding-loop/FR-466/S1}
- **GIVEN** tasks 1.1 and 1.2 marked `{after: none}`, 1.1 waiting on a person, and 1.2's turn ending with a note whose `blocked` reads `needs the schema task 1.1 adds` and that names no `blocked_on`
- **WHEN** the turn ends
- **THEN** the park's `verdict` event records `cause: dependency` and `cause_ref: 1.1`, no ask or inbox item opens for 1.2, its run ends with the ask `withdrawn: queued after 1.1`, and `status` lists `1.2: queued after 1.1`

#### Scenario: three dependency parks place no alert {#coding-loop/FR-466/S2}
- **GIVEN** tasks 1.2, 1.3 and 1.4 marked `{after: none}` whose turns each park with `blocked: task 1.1: the store table is missing` while 1.1 is open
- **WHEN** the third turn parks and the watch ticks
- **THEN** no `change:<id>` hold is placed, the inbox holds no alert for the change, and the stream's own park share is unchanged

#### Scenario: a converged task named in the text keeps the ask {#coding-loop/FR-466/S3}
- **GIVEN** task 1.1 ticked on the loop branch, and 1.2's turn ending with `blocked: task 1.1 left the parser without the new marker`
- **WHEN** the turn ends
- **THEN** the park's cause is `task`, and 1.2 waits with its ask in the inbox

#### Scenario: a cycle keeps the ask {#coding-loop/FR-466/S4}
- **GIVEN** open tasks 1.3 and 1.4 with no marker, so 1.4 is queued after 1.3, and 1.3's turn ending with `blocked: task 1.4 must add the column first`
- **WHEN** the turn ends
- **THEN** the park's cause is `task`, 1.3 waits with its ask in the inbox, and 1.4 stays queued after 1.3

### Requirement: `coding-loop/FR-467` - a converged task re-queues the tasks that waited on it

When a task converges, the runner SHALL put back in the loop's open
tasks each task of its change queued after it by `coding-loop/FR-466`,
and SHALL run it when its other predecessors have converged. When no
loop of the change runs, the watch's next tick SHALL start the change
when it holds a task whose predecessors have all converged, as it starts
any open work. At its first tick under this requirement the watch SHALL
withdraw, as `coding-loop/FR-466` does, each waiting run whose ask begins
`blocked: task ID` or `blocked on an undone task` and names by number an
open task of the same change, and SHALL re-queue it at once when that
task has converged. A waiting run whose cause is a person, a machine or
the task itself SHALL stay waiting.

#### Scenario: the same loop runs the waiting task {#coding-loop/FR-467/S1}
- **GIVEN** task 1.2 marked `{after: none}` queued after 1.1 by a dependency park, and 1.1 waiting on a person
- **WHEN** the person answers 1.1 and its run converges in a loop of the change
- **THEN** a new run of 1.2 starts in that loop after 1.1's commit, and the branch holds 1.1's tick before 1.2's turn starts

#### Scenario: the watch starts the change {#coding-loop/FR-467/S2}
- **GIVEN** task 1.2 queued after 1.1 by a dependency park, and 1.1 converging in a loop that ends without reaching 1.2
- **WHEN** the watch ticks
- **THEN** it starts the change and 1.2's run starts, and the inbox holds no item for 1.2

#### Scenario: the backlog at the first tick {#coding-loop/FR-467/S3}
- **GIVEN** a waiting run of 1.2 with the ask `blocked: task 1.1: the schema is missing` and 1.1 ticked on the base, and a waiting run of 2.2 with the ask `blocked: task 2.1: no parser yet` and 2.1 open
- **WHEN** the watch first ticks
- **THEN** both runs end with the ask `withdrawn: queued after ...`, a new run of 1.2 starts, and 2.2 is listed `queued after 2.1`

#### Scenario: a person's wait stays {#coding-loop/FR-467/S4}
- **GIVEN** task 1.2 waiting on a park whose cause is `person`, and 1.1 converging
- **WHEN** the watch ticks
- **THEN** 1.2's run is still waiting with its ask in the inbox

### Requirement: `coding-loop/FR-468` - a hold the loop placed lifts when its cause is gone

At each tick the watch SHALL re-read the cause of each hold whose `by` is
the loop and SHALL lift it, with `lifted_by: watch` and the `hold_lifted`
row of `coding-loop/FR-445` naming the re-read value, when: for the hold
`change:<id>` of `coding-loop/FR-286`, fewer than three runs of the
change still wait on the ask its reason names, and the alert SHALL close
with it; for a hold `coding-loop/FR-031` placed on the share of own parks,
the same window re-read with each park whose run has since converged or
been withdrawn as queued counted as no park is at or under
`park_ceiling`, and the window SHALL start afresh as after a lift by
command. A hold placed on `cost_ceiling`, and a hold a person or the
orchestrator placed, SHALL NOT be lifted by this requirement.

#### Scenario: a same-ask hold lifts when the runs stop waiting {#coding-loop/FR-468/S1}
- **GIVEN** the hold `change:c` placed by `coding-loop/FR-286` on runs 1.2, 1.3 and 1.4 waiting on one ask, and 1.2's ask answered and its run converged
- **WHEN** the watch ticks
- **THEN** the hold is lifted with `lifted_by: watch`, a `hold_lifted` row names 2 runs waiting, the alert is closed, and the watch starts `c`

#### Scenario: a same-ask hold with three runs waiting stays {#coding-loop/FR-468/S2}
- **GIVEN** the hold of S1 with runs 1.2, 1.3 and 1.4 still waiting on the ask
- **WHEN** the watch ticks
- **THEN** the hold stays, no `hold_lifted` row is written, and the watch starts nothing on `c`

#### Scenario: a park-share hold lifts when its parks converged {#coding-loop/FR-468/S3}
- **GIVEN** `park_ceiling: 0.3`, `cost_window: 10`, and `breaker:c` placed on a window of 6 converged runs and 4 own parks, two of whose runs have since converged after an answer
- **WHEN** the watch ticks
- **THEN** the hold is lifted, the `hold_lifted` row names the share 0.2 and the ceiling 0.3, and the next judgement reads only runs after the lift

#### Scenario: a cost hold and a person's hold stay {#coding-loop/FR-468/S4}
- **GIVEN** `stream:s` placed by the loop over `cost_ceiling`, and `change:d` placed by `mix lagrange.loop pause`, with every parked run of `s` and `d` since converged
- **WHEN** the watch ticks
- **THEN** both holds stay and no `hold_lifted` row is written

## MODIFIED Requirements

### Requirement: `coding-loop/FR-005` — a disputed contract parks its task, not the change

When the coder, or the restart's coder, files a change request as a file
under the change's `scr/`, with its evidence (a failing compile or test,
or a measured gain), the task's run SHALL wait with an ask naming the
request's file, and the loop SHALL go on with the next open task whose
predecessors have converged (`coding-loop/FR-465`); a task queued after
the waiting one SHALL get no run until it converges. `mix
lagrange.loop answer RUN` SHALL decide the ask and resume the same coder
session with the answer and the request's file. A finish repair task
that parks SHALL wait the same way, and the answer SHALL find it from the
loop's record of the repair when the change's `tasks.md` does not hold
it. The answer SHALL find the run's task before it resumes the run, and
a task it cannot find SHALL leave the run waiting.

#### Scenario: a change request {#coding-loop/FR-005/S1}
- **WHEN** the coder of task 2.1 files a change request and task 2.2 is open and marked `{after: none}`
- **THEN** 2.1 waits on a person and 2.2's run starts

#### Scenario: the answer {#coding-loop/FR-005/S2}
- **WHEN** a person answers 2.1's ask
- **THEN** 2.1's coder resumes its own session, and the answer is in its input

#### Scenario: a blocked finish repair takes the answer {#coding-loop/FR-005/S3}
- **GIVEN** a failing finish command and a repair task `finish-1` whose coder parks it as blocked
- **WHEN** the loop ends and a person answers `finish-1`'s ask
- **THEN** its run was waiting, its coder resumes its own session with the answer, and the run converges

#### Scenario: a change request holds the task after it {#coding-loop/FR-005/S4}
- **WHEN** the coder of task 2.1 files a change request and task 2.2 is open with no marker
- **THEN** 2.1 waits on a person, 2.2 is queued after 2.1 and no run of 2.2 starts

### Requirement: `coding-loop/FR-348` - the runner picks a change's next task by affinity within its dependency order

Under `batch_rule: :affinity` the run order of `coding-loop/FR-002` and
`coding-loop/FR-051` SHALL be a topological order of each change's open
tasks, built at each task boundary: a task SHALL be ready when every
task it depends on has converged, and a task SHALL depend on its
predecessors of `coding-loop/FR-465`, every earlier task its text names
by number, every earlier task that shares a path with it, and every
earlier task when either of the two has an empty write set. So a task
runs before an earlier open task only when its `{after:}` marker does
not name that task or the task before it. While a session is open the
runner SHALL take, among the ready tasks of the session's change that
pass the join test of `coding-loop/FR-347`, the one with the highest
affinity to the batch, the earlier in `tasks.md` on a tie; when none
passes, the session SHALL end at the boundary and the next session SHALL
start with the first ready task in `tasks.md` order. The `turn` event of a
task that ran before an earlier open task SHALL name those tasks, and
`mix lagrange.loop run --dry-run` SHALL print its sessions in the order
the runner takes them. Under `:overlap` no task SHALL run before an
earlier open task of its change, whatever its markers.

#### Scenario: a later task joins ahead of an unrelated one {#coding-loop/FR-348/S1}
- **GIVEN** `batch_rule: :affinity`, tasks 1.1 and 1.3 naming paths in `packages/lagrange_loop/lib/lagrange/loop/` and 1.2 a path in `packages/gatehouse/lib/gatehouse/`, 1.3 marked `{after: 1.1}` and no shared path
- **WHEN** the loop runs the change
- **THEN** one session runs 1.1 and then 1.3, a second runs 1.2, and the `turn` event of 1.3 names 1.2

#### Scenario: a marked dependency holds the order {#coding-loop/FR-348/S2}
- **GIVEN** the tasks of S1 with 1.3 marked `{after: 1.2}` instead
- **WHEN** the loop runs the change
- **THEN** 1.2 closes before 1.3 starts, and no `turn` event names a task it ran ahead of

#### Scenario: a shared path is a dependency {#coding-loop/FR-348/S3}
- **GIVEN** tasks 1.1 naming `packages/lagrange_loop/lib/lagrange/loop/batch.ex`, 1.2 naming `packages/gatehouse/lib/gatehouse/run.ex` and `packages/lagrange_loop/lib/lagrange/loop/plan.ex`, and 1.3 naming `packages/lagrange_loop/lib/lagrange/loop/plan.ex` and marked `{after: 1.1}`
- **WHEN** the loop runs the change
- **THEN** 1.3 starts after 1.2 closed

#### Scenario: an empty write set is a barrier {#coding-loop/FR-348/S4}
- **GIVEN** tasks 1.1 and 1.4 naming paths in `packages/lagrange_loop/lib/lagrange/loop/`, 1.2 a path in `packages/gatehouse/lib/gatehouse/`, 1.3 whose write set is empty, and 1.4 marked `{after: 1.1}`
- **WHEN** the loop runs the change
- **THEN** 1.4 starts after 1.2 and 1.3 closed

#### Scenario: the dry-run plan shows the same order {#coding-loop/FR-348/S5}
- **GIVEN** the tasks of S1
- **WHEN** a person runs `mix lagrange.loop run --dry-run` under `batch_rule: :affinity` and again under `:overlap`
- **THEN** the first prints session 1 with 1.1 and 1.3 and session 2 with 1.2, and the second prints three sessions in `tasks.md` order

#### Scenario: a task that names an earlier one {#coding-loop/FR-348/S6}
- **GIVEN** the tasks of S1 with 1.3's text reading "extend the function task 1.2 adds"
- **WHEN** the loop runs the change
- **THEN** 1.2 closes before 1.3 starts

#### Scenario: the default order holds without a marker {#coding-loop/FR-348/S7}
- **GIVEN** the tasks of S1 with no marker on 1.3
- **WHEN** the loop runs the change
- **THEN** 1.2 closes before 1.3 starts, and no `turn` event names a task it ran ahead of
