## MODIFIED Requirements

### Requirement: `coding-loop/FR-381` - a run whose process is gone does not stay running

A task run in state `running` SHALL count as live only while the process
that runs it exists: the loop's owner while the loop has no outcome, or
the `answer` process that resumed it, whose OS pid its `answered` event
records. When the watch starts and on each tick, it SHALL return each
task run in state `running` that is not live to `waiting` with its ask
and kept ref when it has an ask, and to `failed` otherwise, recording a
`reaped` run event, and the reaped run SHALL be answerable again. A run
with no ask whose loop has an `orphaned` event and whose worktree exists
SHALL instead keep its working tree under its ref and return to
`waiting` with an ask naming the owner that ended. The watch SHALL answer
that ask once, in a process of its own that records `rule:orphaned` as
who answered, and SHALL start no other loop of the run's change while
the run waits on that ask or its answer runs; a run it has answered once
SHALL wait for a person when it is reaped again. When any step of
`answer` fails after it resumed the run, `answer` SHALL return the run to `waiting` with its ask and
kept ref, SHALL print one line naming the failed step, and SHALL exit 1
without raising.

#### Scenario: a ghost under an ended loop {#coding-loop/FR-381/S1}
- **GIVEN** a task run in state `running` with an ask and a kept ref, whose loop's outcome is `waiting`, and whose newest `answered` event names a pid that does not exist
- **WHEN** the watch ticks
- **THEN** the run is `waiting` with the same ask and ref, a `reaped` event names it, and `mix lagrange.loop answer` on it starts the answer's turn

#### Scenario: a live answer is left alone {#coding-loop/FR-381/S2}
- **GIVEN** the run of S1 whose `answered` event names the pid of a live process
- **WHEN** the watch ticks
- **THEN** the run is still `running` and no `reaped` event is recorded

#### Scenario: a running run with no ask {#coding-loop/FR-381/S3}
- **GIVEN** a task run in state `running` with no ask, whose loop ended `failed` with no `orphaned` event and whose owner is gone
- **WHEN** the watch starts
- **THEN** the run is `failed` and a `reaped` event names it

#### Scenario: a dirty tree stops the answer, nothing lost {#coding-loop/FR-381/S4}
- **GIVEN** a waiting run with a kept ref that changes `lib/app.ex`, and an uncommitted change to `lib/app.ex` in its worktree made after it parked
- **WHEN** a person runs `mix lagrange.loop answer` on it
- **THEN** the command exits 1 with one line naming the restore of the kept ref and `lib/app.ex`, raises no error, the run is `waiting` with its ask and ref, and the uncommitted change is still in the file

#### Scenario: an orphaned run is parked with its tree and resumed once {#coding-loop/FR-381/S5}
- **GIVEN** a task run in state `running` with no ask, whose loop has an `orphaned` event naming owner 4242, and whose worktree holds an uncommitted change to `lib/a.ex`
- **WHEN** the watch ticks twice
- **THEN** after the first tick the run is `waiting` with an ask naming owner 4242, its ref holds the change to `lib/a.ex`, the worktree is clean, and a `reaped` event says `to` `waiting`; after the second tick an `answered` event records `rule:orphaned`, the answer's turn starts on a tree holding the change to `lib/a.ex`, and no other loop of the change was started

#### Scenario: a second orphan waits for a person {#coding-loop/FR-381/S6}
- **GIVEN** the run of S5 after the watch's answer, whose answer process has since ended with the run `running`
- **WHEN** the watch ticks twice
- **THEN** the run is `waiting` with its ask and ref, a `reaped` event names it, no second `answered` event is recorded, and `mix lagrange.loop answer` on it starts the answer's turn

#### Scenario: an orphaned run with no worktree fails {#coding-loop/FR-381/S7}
- **GIVEN** a task run in state `running` with no ask, whose loop has an `orphaned` event and whose worktree no longer exists
- **WHEN** the watch ticks
- **THEN** the run is `failed` and a `reaped` event names it
