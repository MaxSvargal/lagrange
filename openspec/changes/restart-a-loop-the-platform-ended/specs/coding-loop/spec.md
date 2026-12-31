## ADDED Requirements

### Requirement: `coding-loop/FR-12496` - a change is parked only when its own work failed

The watch SHALL park a change for a person or the orchestrator only when the
change's own work failed: a crash of class `change` whose error is not the
host's, a `stalled` or `refused` verdict, or a run withdrawn for a reason that
is not the platform's. A loop that a hold, a dependency, a moved base, a task
done or gone on the base, a newer loop, a run past its wait, a dead delivery, a
duplicate start or the host ended SHALL count as `transient` when no such
failure stands beside it: the watch starts the change again once the cause is
gone, within `health: [failed_retries:]` and the ceiling of `coding-loop/FR-570`,
and files no item before those are used. The reading SHALL hold for loops that
ended before it: an open item it no longer justifies closes at the next tick.
A failed loop whose events name no cause SHALL start again at most once; when
the next one ends with no cause too, one orchestrator item SHALL call it a
platform fault and name the loop and the missing record. One tick SHALL start at
most the free turns of the machine's limit, however many changes are due. Every
path that ends a loop `failed` SHALL record its reason, and the daily prune SHALL
keep that record until a later loop of the change converges.

#### Scenario: a loop the platform ended starts again {#coding-loop/FR-12496/S1}
- **GIVEN** change `c` with an open item `failed:c:merits`, whose loop failed only by a run withdrawn as "retried on a moved base", "done on main at SHA", "held by its dependency x, which has not landed" or "its loop was superseded by loop N", or by a crash on "permission denied" or "git reset timed out"
- **WHEN** the watch ticks
- **THEN** the item closes and none opens, and `c` starts at once after a withdrawal, after the backoff after a crash of the host, and when `x` landed after the hold on `x`

#### Scenario: a failure of the change's own work asks once {#coding-loop/FR-12496/S2}
- **GIVEN** change `c` whose loop holds a crash in its own code, a verdict `stalled` or `refused`, or a run withdrawn as "settled: the task cannot be built as written", beside a run withdrawn as "done on main at SHA"
- **WHEN** the watch ticks twice
- **THEN** `c` is not started and one item `failed:c:merits` stands

#### Scenario: no recorded cause is a platform fault after one start {#coding-loop/FR-12496/S3}
- **GIVEN** change `c` whose loop failed with no event that names a cause
- **WHEN** the watch ticks 11 minutes later, and the loop it starts fails with no cause too
- **THEN** `c` started once, and one orchestrator item `failed:c:unrecorded` names the second loop and the missing record and recommends no edit of `c`

#### Scenario: many due changes start no storm {#coding-loop/FR-12496/S4}
- **GIVEN** five changes the platform ended, all due, and a limit of 2 turns with none in use
- **WHEN** the watch ticks
- **THEN** it starts 2 and the other 3 wait on the limit; a change the platform ended three times in a row with `failed_retries` 2 is not started and has one orchestrator item

#### Scenario: the cause outlives the prune {#coding-loop/FR-12496/S5}
- **GIVEN** a failed loop of `c` with a withdrawal and a turn event, both 20 days old
- **WHEN** the daily prune runs, then a later loop of `c` converges and the prune runs the next day
- **THEN** the first prune removes the turn alone and the second removes the withdrawal

## MODIFIED Requirements

### Requirement: `coding-loop/FR-570` - every failed loop is retried for a transient cause or parked with a question

At the first tick after a loop ends `failed` that no rule of
`coding-loop/FR-273`, `coding-loop/FR-325`, `coding-loop/FR-385` or
`coding-loop/FR-476` takes, the watch SHALL give the loop one class from its
recorded events: `transient` when it ended on an OOM kill or a signal, a turn
or unit timeout, a harness fault, a gate that ended on the environment or on
load, a preflight refusal with exit 75, or a fault the platform attributes to
the host (`coding-loop/FR-499`), or when the platform ended it and no work of
the change failed; `unrecorded` when no event names a cause; `merits` otherwise
(`coding-loop/FR-12496`). A `transient` loop SHALL
start again from its branch, under the usual limits, claims and holds, after a
backoff of 10 minutes that doubles with each retry up to 60 minutes, at most
`health: [failed_retries:]` times (default 2) per change and class. A `merits`
loop, or a `transient` one past its retries, SHALL be parked with one inbox
item addressed to the orchestrator that names the change, the class, the
first line of the last error, the changes waiting on it, and a recommended
answer: `mix lagrange.loop run CHANGE --from RUN` for `transient`, an SCR or a
task edit for `merits`. An `unrecorded` loop SHALL start again once, as a
`transient` one, and then be parked as a platform fault. A failed loop SHALL never be left with neither a
pending retry nor an open item. A change whose newest loop ended `failed` or
`stalled` past its retries (`coding-loop/FR-665`, `coding-loop/FR-478`) SHALL
keep its item and SHALL start again from that loop's branch once the base
moves past that loop's commit (a pin raise moves it too), with no hand-back
(`coding-loop/FR-609`), under the ceiling below. Over every path that starts
a change whose newest loop ended `failed` or `stalled` (this rule, `coding-loop/FR-273`,
`coding-loop/FR-325`, `coding-loop/FR-385`, `coding-loop/FR-476` and a
tick's fresh start of an approved change), the watch SHALL start at most
`failed_retries` plus one loops of that change in any 24 hours; past that
ceiling it SHALL start none of them by any path, and SHALL park the change
with the one item above, naming the count, until the item is answered.

#### Scenario: a timed-out turn is retried after its backoff {#coding-loop/FR-570/S1}
- **GIVEN** change `c` whose loop ended `failed` with a `harness_fault` event whose reason is a turn timeout and no hold, and `failed_retries` 2
- **WHEN** the watch ticks at once and again 11 minutes later
- **THEN** the first tick starts nothing and the second starts `c` from the failed loop's branch, recording retry 1 of 2 with the class `transient`

#### Scenario: a crash on merits asks once {#coding-loop/FR-570/S2}
- **GIVEN** change `d` whose loop ended `failed` with a `crashed` event of class `change` and two changes that depend on `d`
- **WHEN** the watch ticks twice
- **THEN** `d` is not started, and one orchestrator item names `d`, the class `merits`, the error's first line and both dependants, and the second tick adds no item

#### Scenario: retries run out and the change is parked {#coding-loop/FR-570/S3}
- **GIVEN** change `e` with two `transient` retries, each ended `failed` on an OOM kill
- **WHEN** the watch ticks after the second retry ends
- **THEN** `e` is not started again and one orchestrator item names `e`, `transient`, the count 2 and the command `mix lagrange.loop run e --from RUN`

#### Scenario: a loop that fails at every start stops at the daily ceiling {#coding-loop/FR-570/S4}
- **GIVEN** change `f` whose every loop ends `failed` within a minute of its start, alternately on a harness fault whose hold lifts at once (`coding-loop/FR-385`) and on an orphaned unit (`coding-loop/FR-273`), and `failed_retries` 2
- **WHEN** the watch ticks every minute for 24 hours
- **THEN** at most 3 loops of `f` start in those 24 hours, and one orchestrator item names `f` and the count 3, and no later tick starts `f` until the item is answered

#### Scenario: a change past its retries comes back on a moved base {#coding-loop/FR-570/S5}
- **GIVEN** change `h` whose three newest loops failed on their merits with `failed_retries: 2`, and change `s` whose three newest loops stalled on one task with one finding with `stall_retries: 2`, all at the base's head
- **WHEN** the watch ticks, then main moves past those loops' commit and the watch ticks again
- **THEN** the first tick starts neither and keeps each one's person item, and the second starts both from their newest loops' branches with no `handed_back` event

### Requirement: `coding-loop/FR-10236` - the loop store has the indexes its reads use and sheds what no reader needs

The loop store SHALL carry an index for each filter its read actions use on
`events`, `holds`, `task_runs`, `loops` and `items`, created by a migration that
is a no-op where the index exists. Once per UTC day the watch tick SHALL remove,
in the database, the events older than 14 days that no waiting, running or
stalled run owns and that are no cause of a failed loop whose change has not
converged since (`coding-loop/FR-12496`), the items closed over 7 days ago (a
digest item stays, it keeps its commit single) and the holds lifted over 14 days ago.

#### Scenario: the hot reads scan an index {#coding-loop/FR-10236/S1}
- **GIVEN** the loop store after its migrations, with `enable_seqscan` off
- **WHEN** the plan of each hot read of events, holds, task runs, loops and items is asked
- **THEN** every plan names an index scan and every named index exists in `pg_indexes`

#### Scenario: the daily tick prunes the windows {#coding-loop/FR-10236/S2}
- **GIVEN** an event 20 days old, one 3 days old, one 20 days old of a waiting run, an item closed 8 days ago, a digest closed 8 days ago and a hold lifted 15 days ago
- **WHEN** the tick prunes twice on the same UTC day
- **THEN** the first prune removes the old event, the closed item and the hold and keeps the others, and the second does nothing
