## ADDED Requirements

### Requirement: `coding-loop/FR-2019` - a slot is refilled at the hand-back

The watch SHALL run its start pass when a loop or lane ends, whatever its outcome, and not only at its next tick; a
pass already running SHALL take the end into account instead of a second pass. While a slot is free and a change is
startable, the pass SHALL start it. No state of a check SHALL make a startable change wait: not a running, red, held
or empty landing queue, not a red base, and not the unchecked, queued or red state of a dependency the change may
stack on (`coding-loop/FR-2020`).

#### Scenario: the next change starts within a minute of a hand-back {#coding-loop/FR-2019/S1}
- **GIVEN** a watch with a target of 2 slots, two running loops of changes `a` and `b`, a startable change `c`, and a tick interval of 10 minutes
- **WHEN** the loop of `a` ends with outcome `queued` one minute after a tick
- **THEN** a loop of `c` starts within 60 seconds of the end of `a`'s loop, before the next tick

#### Scenario: a held landing queue does not hold a start {#coding-loop/FR-2019/S2}
- **GIVEN** the watch of S1, a landing queue held on a red base, and the loop of `a` ending with outcome `queued`
- **WHEN** the start pass runs
- **THEN** `c` starts, and no event of the pass names the queue's hold as a reason to wait

### Requirement: `coding-loop/FR-2020` - a dependent stacks on any handed-back branch

For a start, a dependency that is not met (`verification/FR-1293`) but has a pushed branch whose newest loop or lane
ended with a hand-back of any outcome other than a dropped change SHALL count as met. The watch SHALL cut the
dependent's branch from the merge of the newest head of each such dependency onto the base, record `stacked_on` with
each dependency and head on the run's start event, and name them in the coder's brief. A queued dependency SHALL keep
the rule of `coding-loop/FR-558`. A dependency with no pushed branch SHALL keep the dependent waiting, and the wait
SHALL name that dependency.

#### Scenario: a dependent starts on an unqueued, unchecked branch {#coding-loop/FR-2020/S1}
- **GIVEN** a change `b` that depends on `a`, and `a`'s branch pushed with a hand-back but not queued, its review blocked
- **WHEN** the start pass runs with a free slot
- **THEN** `b`'s branch starts from the merge of `a`'s head onto the base, its start event records `stacked_on: [a@HEAD]`, and `b`'s brief names `a`'s head

#### Scenario: a red dependency still stacks {#coding-loop/FR-2020/S2}
- **GIVEN** the changes of S1, and `a`'s newest landing check red
- **WHEN** the start pass runs with a free slot
- **THEN** `b` starts stacked on `a`'s head as in S1

#### Scenario: a dependency without a branch keeps the wait {#coding-loop/FR-2020/S3}
- **GIVEN** a change `b` that depends on `a`, and no pushed branch of `a`
- **WHEN** the start pass runs
- **THEN** `b` does not start and its waiting reason names `a` and "no branch to stack on"

### Requirement: `coding-loop/FR-2021` - a stacked branch moves forward with its dependency

For each branch with `stacked_on`, the loop SHALL act on each named dependency's next event without an agent: when the
dependency lands, merge the new base into the dependent's branch; when the dependency's branch gets a new head (a
repair), merge that head; when the dependency is replaced by another branch or dropped, re-cut the dependent's own
commits onto the base, or onto the replacing head. A merge or re-cut that conflicts SHALL add a repair task with the
conflicting paths at the head of the dependent's open tasks, and SHALL hold neither the dependent's slot nor any other
change. The dependent's landing entry SHALL stay behind its dependencies' (`coding-loop/FR-459`).

#### Scenario: a landing moves its dependents {#coding-loop/FR-2021/S1}
- **GIVEN** `b` stacked on `a`, and `a` landing as base commit `M2`
- **WHEN** the loop handles `a`'s `landed` event
- **THEN** `b`'s branch contains `M2`, its `stacked_on` is empty, and no agent session ran for the merge

#### Scenario: a repaired dependency is merged in {#coding-loop/FR-2021/S2}
- **GIVEN** `b` stacked on `a@H1`, and `a` repaired to `a@H2`
- **WHEN** the loop handles `a`'s new head
- **THEN** `b`'s branch contains `H2` and its `stacked_on` names `a@H2`

#### Scenario: a dropped dependency re-cuts the dependent {#coding-loop/FR-2021/S3}
- **GIVEN** `b` stacked on `a@H1` with two commits of its own, and `a` dropped from the queue
- **WHEN** the loop handles `a`'s `dropped` event
- **THEN** `b`'s branch is the base plus `b`'s two commits, without `H1`

#### Scenario: a conflict becomes a repair task {#coding-loop/FR-2021/S4}
- **GIVEN** `b` stacked on `a`, and `a`'s landing changes a line `b` also changed
- **WHEN** the loop merges the new base into `b`
- **THEN** the merge is aborted, `b`'s first open task is a repair task naming the conflicting path, and the start pass still starts other changes

### Requirement: `coding-loop/FR-2022` - a session's own end costs the change nothing

Every agent session the loop or a lane launcher starts SHALL run in its own transient unit, so that the end of the
pass or unit that launched it does not end it. A session whose stream ends without its hand-back (its process killed,
the CLI's refusal, a usage limit) SHALL be recorded as `lost` with its last event, and SHALL be resumed on its session
id on any account with room, or, without a session id, restarted on the same branch, at once; neither SHALL count
towards the change's restart or generation budget. That budget SHALL count only hand-backs that closed no task for
the change's own cause (`coding-loop/FR-442`).

#### Scenario: a session outlives its launcher {#coding-loop/FR-2022/S1}
- **GIVEN** a launcher run as a oneshot unit with the default kill mode
- **WHEN** it starts a session and exits
- **THEN** the session runs on in its own unit and its process is alive one minute later

#### Scenario: a lost session is resumed without spending the budget {#coding-loop/FR-2022/S2}
- **GIVEN** a change with a restart budget of 6 and 5 spent, and its session killed after its first tool call
- **WHEN** the watch reads the session's end
- **THEN** it records `lost` with the last event, resumes the session on its id, and the budget still shows 5 spent

#### Scenario: a dependency wait spends no budget {#coding-loop/FR-2022/S3}
- **GIVEN** the change of S2, and a hand-back that closed no task and names an unlanded dependency as the cause
- **WHEN** the watch records the hand-back
- **THEN** the budget still shows 5 spent

### Requirement: `coding-loop/FR-2030` - a finished change enters the train and frees its slot at once

When the last open task of a change closes, the loop SHALL push the run's branch, add a landing queue entry for its
head, record `handed_off` and end, without running the finish gate in the slot and without waiting for the lander;
the end SHALL start the watch's start pass (`coding-loop/FR-2019`). The lander SHALL run the finish gate and its
rehearsal on check capacity, and a red finish SHALL become a fix task of the change (`coding-loop/FR-2024`). This
SHALL be the loop's behaviour with no setting.

#### Scenario: the slot returns before the finish gate {#coding-loop/FR-2030/S1}
- **GIVEN** a loop with no landing setting, a change whose last task just closed, and a lander that has not answered
- **WHEN** the run ends its last task
- **THEN** the branch is on the mirror, a queue entry names its head, `handed_off` is recorded and the slot is free within 60 s

#### Scenario: a red finish becomes a fix task {#coding-loop/FR-2030/S2}
- **GIVEN** a handed-off change whose finish gate in the lander is red on a test
- **WHEN** the verdict is recorded
- **THEN** the change has an open fix task naming the failing test, and the start pass may start it in any free slot
