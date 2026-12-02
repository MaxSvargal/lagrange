## ADDED Requirements

### Requirement: `coding-loop/FR-1988` - a turn the agent never ran is a harness fault, retried once in a fresh session

A coder turn that reports no output tokens, no tool call and no spend, or
whose delivery process exited non-zero before the agent answered, SHALL be
recorded as a `harness_fault` event with class `empty_turn`, naming the
session, the account and the last error line of the delivery log, and
SHALL NOT be recorded as a `stalled` verdict. After the first such turn of
a task the runner SHALL call the task once in a fresh session whose prompt
carries the run's handoff or closing note. After a second such turn of the
same task the runner SHALL park the run on a harness ask and SHALL open or
update one alert per loop host and class `empty_turn`. Neither turn SHALL
count in the stream breaker's window.

#### Scenario: an empty resumed turn retries in a fresh session {#coding-loop/FR-1988/S1}
- **GIVEN** a parked run answered, and a scripted agent whose resumed call returns no output, no tool call and no spend, then a fresh call that edits `lib/app.ex` and closes
- **WHEN** the runner delivers the answer
- **THEN** a `harness_fault` event with class `empty_turn` is recorded, no `stalled` verdict is recorded, the second call carries no resume and its prompt holds the run's handoff, and the task closes

#### Scenario: two empty turns park the run and open one alert {#coding-loop/FR-1988/S2}
- **GIVEN** a scripted agent whose resumed and fresh calls both return no output, and a second run on the same host whose calls do the same
- **WHEN** the runner delivers both answers
- **THEN** each run waits on an ask that starts "the agent did not run", no third call is made, and exactly one open alert names the host and class `empty_turn`

#### Scenario: a delivery that exits before the agent is the same fault {#coding-loop/FR-1988/S3}
- **GIVEN** a delivery whose agent command exits with status 1 after printing "** (Mix) Can't continue due to errors on dependencies"
- **WHEN** the runner records the turn
- **THEN** the `harness_fault` event's data holds that line and the verdict is not `stalled`

#### Scenario: an empty turn leaves the stream window {#coding-loop/FR-1988/S4}
- **GIVEN** a stream with `cost_window` 10, nine closed tasks and four runs whose only turns were empty
- **WHEN** the watch checks the stream breaker with `park_ceiling` 0.3
- **THEN** no `stream:` hold is placed
