## ADDED Requirements

### Requirement: `coding-loop/FR-2062` - the ready task with the longest chain behind it starts first

At each watch tick the loop SHALL give each open task of an approved or in-progress change a priority: the number of
tasks on the longest chain of open tasks that wait on it through `{after:}` edges (`spec-process/FR-003`), directly or
transitively, in any open change, the task itself counted. The watch SHALL start first the change that holds the
ready task of the highest priority, and the runner SHALL take first, among a session's ready tasks, the one of the
highest priority; equal priorities SHALL be ordered by the summed `{tokens:}` of their chains when every task on them
has one, then by `coding-loop/FR-492`, then by task order. `mix lagrange.loop status` SHALL print beside each
approved change its highest task priority and the chain behind it.

#### Scenario: the head of the long chain starts first {#coding-loop/FR-2062/S1}
- **GIVEN** room for one loop, ready task `a#1.1` with three tasks of `b` and `c` waiting on it in a chain, and ready task `d#1.1` with none
- **WHEN** the watch decides the start
- **THEN** it starts `a`, and status prints priority 4 for `a` with the chain `a#1.1 -> b#1.1 -> b#1.2 -> c#1.1`

#### Scenario: inside a change the longer chain goes first {#coding-loop/FR-2062/S2}
- **GIVEN** a running change with ready tasks `1.1` (one task waits on it) and `1.3` (none)
- **WHEN** the runner picks the next task
- **THEN** it takes `1.1`

#### Scenario: a tie falls back to the change count {#coding-loop/FR-2062/S3}
- **GIVEN** two ready tasks of priority 1 without full estimates, in changes on which two and zero changes wait
- **WHEN** the watch decides the start
- **THEN** it starts the change two changes wait on

### Requirement: `coding-loop/FR-2063` - turns, gate runs and lane starts wait in one queue by that priority

On each host every waiting loop turn, gate run and lane start SHALL wait in one queue, ordered by the priority of
`coding-loop/FR-2062` of the task it serves (a gate run: the task it gates; a lane start: its highest task; else 0)
plus one for each full ten minutes it has waited, then by enqueue time. Whenever the room rule of
`coding-loop/FR-1922` has room, the head of the queue SHALL be admitted, whatever its kind. `mix gatehouse.heavy
status` SHALL list the queue with each entry's kind, task, priority and wait.

#### Scenario: a gate run with work behind it goes before a new turn {#coding-loop/FR-2063/S1}
- **GIVEN** a full host, a waiting turn for a task of priority 1 enqueued first and a waiting gate run for a task of priority 5
- **WHEN** room for one opens
- **THEN** the gate run is admitted and the turn keeps waiting

#### Scenario: waiting raises a low entry {#coding-loop/FR-2063/S2}
- **GIVEN** a turn of priority 1 that has waited 40 minutes and a gate run of priority 4 enqueued now
- **WHEN** room for one opens
- **THEN** the turn, at 5, is admitted

#### Scenario: the queue admits nothing without room {#coding-loop/FR-2063/S3}
- **GIVEN** the queue of S1 and a room rule that reports no room
- **WHEN** the watch ticks
- **THEN** nothing is admitted and status lists both entries with their priorities
