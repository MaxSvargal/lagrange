## ADDED Requirements

### Requirement: `coding-loop/FR-725` - a loop whose gate runs remotely, or would wait past a bound, parks on it and gives back its slot

After the route of `coding-loop/FR-723` has chosen a seat for a task's
`precommit` gate, the check SHALL decide whether the loop parks:

- a remote seat SHALL run the gate detached (`testing/FR-1446`), and the
  loop SHALL park;
- the local seat with a predicted finish over `loop:
  [park_gate_after_s:]` (default 300 s), while some remote seat answers
  under its own ceiling, SHALL send the gate detached to the remote seat
  with the earliest predicted finish among them, with a route line that
  says `park`, and the loop SHALL park;
- otherwise the gate SHALL run locally and attached, and the loop SHALL
  keep its slot.

A loop that parks SHALL keep the slot's tree under the run's kept ref,
SHALL move the task run to the state `gating` with the gate run's id, its
seat, the tree it sent and the loop host's name, SHALL keep the coder
session id on the run, SHALL record a `gate_parked` event with those
fields and the predicted finish, SHALL return its slot as
`coding-loop/FR-587` states, and SHALL end with the outcome `gating`, its
unit exiting 0. A `gating` run SHALL open no inbox item, and the watch
SHALL start no other loop of its change while it is `gating`. With
`GATEHOUSE_LOCAL_ONLY=1`, a `verify_host` or a gate other than
`precommit`, the loop SHALL NOT park.

#### Scenario: a remote gate parks the loop {#coding-loop/FR-725/S1}
- **GIVEN** a loop in slot 3 after a turn, a route that chooses `check-178`, and a remote command that prints `lane-gate: run R1 of REPO detached` and exits 0
- **WHEN** the run's check runs `precommit`
- **THEN** the task run is `gating` with `gate_run` R1, `gate_seat` `check-178`, the sent tree and the host's name; its session id is unchanged; the kept ref holds the turn's tree; slot 3 has no owner; a `gate_parked` event and a `slot_returned` event are recorded; and the loop's outcome is `gating`

#### Scenario: a short local gate keeps its slot {#coding-loop/FR-725/S2}
- **GIVEN** a route that chooses the local seat with a `mix precommit` duration of 161 s, and `park_gate_after_s` unset
- **WHEN** the run's check runs `precommit`
- **THEN** the local gate runs attached in the slot, the slot keeps its owner, the run stays `running`, and no `gate_parked` event is recorded

#### Scenario: a long local wait parks on a remote seat {#coding-loop/FR-725/S3}
- **GIVEN** a route that chooses the local seat with a duration of 3205 s, and a remote seat that answers under its ceiling
- **WHEN** the run's check runs `precommit`
- **THEN** the remote command runs with `--detach` for that seat, the gate log's route line says `park`, and the loop parks as in S1

#### Scenario: a long local wait with no remote seat keeps the slot {#coding-loop/FR-725/S4}
- **GIVEN** the local duration of S3, and every remote seat at or over its ceiling
- **WHEN** the run's check runs `precommit`
- **THEN** the local gate runs attached and the loop keeps its slot

#### Scenario: a parked change starts no second loop {#coding-loop/FR-725/S5}
- **GIVEN** the `gating` run of S1 and room for a loop
- **WHEN** the watch ticks while the seat reports the run as `running`
- **THEN** no loop of the run's change starts, no inbox item is open for it, and `status` lists the run as `gating on check-178`

### Requirement: `coding-loop/FR-726` - the verdict wakes a parked loop on a warm slot

Each tick, the watch SHALL ask the seat of each `gating` run whose host is
its own for the run's status, in its own process and with no Mix task.
When the status is `exit N`, the watch SHALL make the change ready with a
wake, ranked before every other ready change, and start `mix lagrange.loop
wake RUN` as a loop unit. The woken loop SHALL take a slot, waiting as
`coding-loop/FR-586` states: the slot it last held if that is free, else a
free slot whose build key equals the key of the kept ref's commit, else
any free slot. It SHALL switch the slot to the run's branch with the kept
tree, SHALL attach to the gate run by id (`testing/FR-1446`), write its
gate log, and record one `gate_run` event. On a green verdict, the run
SHALL move to `running`, the task SHALL close with its tick and commit on
the recorded verdict, and the loop SHALL go on to the next task in the same
slot. On a red verdict, the run SHALL move to `running` and the coder
session SHALL resume with the gate's findings as the next turn's input
(`coding-loop/FR-003`). When the slot's path differs from the one the
session last ran in, the wake SHALL place the session's transcript under
the new path, under the session's account, before it resumes.

#### Scenario: a green verdict goes on to the next task {#coding-loop/FR-726/S1}
- **GIVEN** the `gating` run of `coding-loop/FR-725/S1` on task 1.1 of a change with an open task 1.2, slot 3 now held by another loop, a free slot 5 with the kept commit's build key and a free slot 6 with another key, and a seat that reports `exit 0`
- **WHEN** the watch ticks
- **THEN** the wake takes slot 5, task 1.1 is ticked and committed on the run's branch with the kept tree, the run is `converged`, and the next turn runs task 1.2 in slot 5

#### Scenario: a red verdict resumes the same session {#coding-loop/FR-726/S2}
- **GIVEN** the `gating` run of `coding-loop/FR-725/S1` with session S, a free slot 3, and a seat that reports `exit 1` with a summary line naming step `test`
- **WHEN** the watch ticks
- **THEN** the wake takes slot 3 at the kept tree, the stubbed coder is called with `--resume S` and a prompt holding the `test` finding, and one `gate_run` event with exit 1 is recorded

#### Scenario: a wake on another slot carries the transcript {#coding-loop/FR-726/S3}
- **GIVEN** the red run of S2 whose session last ran in slot 3, slot 3 held by another loop, and a free slot 5
- **WHEN** the wake resumes the session
- **THEN** the session's transcript exists under the project directory of slot 5 for the session's account before the stubbed coder is called with `--resume S`

#### Scenario: a running gate leaves the change parked {#coding-loop/FR-726/S4}
- **GIVEN** the `gating` run of `coding-loop/FR-725/S1` and a seat that reports `running`
- **WHEN** the watch ticks
- **THEN** no wake starts and the run stays `gating`

#### Scenario: a wake ranks first {#coding-loop/FR-726/S5}
- **GIVEN** room for one loop, an ended `gating` run of change A, and a startable change B of a lower priority number
- **WHEN** the watch ticks
- **THEN** the wake of A starts and B waits

### Requirement: `coding-loop/FR-727` - a lost verdict, an expired session or another host never strands a parked gate

The watch SHALL wake a `gating` run as lost when its status is `lost`,
when the seat does not know its id, or when it still reads `running` past
the run's wall bound (`deployment/FR-448`) plus `loop:
[gate_status_grace_s:]` (default 600 s). The woken loop SHALL record
`gate_lost` and run the gate again from the kept tree, deciding to park by
`coding-loop/FR-725`. After a second loss on the same tree, it SHALL run the
gate locally and attached and keep its slot. A seat that does not answer
SHALL NOT count as a loss before that bound, and `status` SHALL list the
run as unreachable since its first failed read. A watch whose host is not
the run's host SHALL list the run as `gating on HOST` and SHALL NOT wake
it or start a loop of its change. When the coder session does not resume,
the wake SHALL start a fresh session with the task, the kept diff's paths
and the findings, SHALL record `session_lost` with the reason, and SHALL
keep the run's attempt count. When the kept ref is gone, the run SHALL
move to `failed` with that reason, and an inbox item SHALL go to the
orchestrator.

#### Scenario: a lost run gates again {#coding-loop/FR-727/S1}
- **GIVEN** a `gating` run whose seat reports `lost`, and a free slot
- **WHEN** the watch ticks
- **THEN** the wake records `gate_lost`, restores the kept tree, and runs the check again through the route

#### Scenario: a second loss runs locally {#coding-loop/FR-727/S2}
- **GIVEN** the run of S1 whose rerun parked on the same tree and was reported `lost` again
- **WHEN** the watch ticks
- **THEN** the local gate runs attached in the slot, the slot keeps its owner, and two `gate_lost` events name the tree

#### Scenario: an unreachable seat is not yet a loss {#coding-loop/FR-727/S3}
- **GIVEN** a `gating` run with a wall bound of 3600 s that started 1000 s ago, and a seat whose status read fails, with a stubbed clock
- **WHEN** the watch ticks, and ticks again at 4300 s
- **THEN** the first tick starts no wake and `status` lists the run as unreachable; the second tick wakes it as lost

#### Scenario: another host does not wake it {#coding-loop/FR-727/S4}
- **GIVEN** a `gating` run whose host is `dev1`, a seat that reports `exit 0`, and a watch of the same repository whose host is `mac`
- **WHEN** that watch ticks with room
- **THEN** no wake and no loop of the change starts, and `status` lists the run as `gating on dev1`

#### Scenario: an expired session starts fresh {#coding-loop/FR-727/S5}
- **GIVEN** the red wake of `coding-loop/FR-726/S2` and a stubbed coder that refuses `--resume S`
- **WHEN** the wake resumes the session
- **THEN** the coder is called again with a new session id and a prompt holding the task, the kept diff's paths and the `test` finding; a `session_lost` event is recorded; and the run's attempt count is one more than before the park

#### Scenario: a gone kept ref fails the run {#coding-loop/FR-727/S6}
- **GIVEN** an ended `gating` run whose kept ref was deleted
- **WHEN** the wake starts
- **THEN** the run is `failed` naming the missing ref, the slot it took is returned, and one inbox item addressed to the orchestrator is open

### Requirement: `coding-loop/FR-728` - `metrics` prints the share of loop wall time with an agent turn running

`mix lagrange.loop metrics` SHALL print, per day and over the window, the
share of loop wall time with an agent turn running, as `turn share`, with
the target `>= 80 %`, and `--json` SHALL give it as `turn_share`. The share
SHALL be read from the run records: for each span of a loop unit, from
`loop_started` or `wake_started` to `loop_ended`, `stopped` or `crashed`,
the sum of the `wall_ms` of its `turn` events over the span's length,
summed over the spans that ended in the day. The time between a loop's end
with the outcome `gating` and its wake SHALL count in no span.

#### Scenario: the share of one day {#coding-loop/FR-728/S1}
- **GIVEN** two spans that ended today: one of 1000 s holding turns of 600 s and 200 s, and one of 1000 s holding a turn of 400 s
- **WHEN** `mix lagrange.loop metrics --days 1 --json` runs
- **THEN** `turn_share` for today is 60.0, and the printed row reads `turn share 60.0 % (target >= 80 %)`

#### Scenario: a parked gate is not loop time {#coding-loop/FR-728/S2}
- **GIVEN** a loop that ran a 300 s turn in a 400 s span, ended `gating`, and was woken 3600 s later for a span of 200 s with a turn of 150 s
- **WHEN** `metrics` reads the day
- **THEN** `turn_share` is 75.0, from 450 s of turns over 600 s of spans
