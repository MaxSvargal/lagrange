## ADDED Requirements

### Requirement: `coding-loop/FR-674` - status shows what runs a running run

`mix lagrange.loop status` SHALL show, next to each task run in state
`running`, the unit and pid of the process that runs it, whether that
process is alive, and the time since the run's last event. The process is
the `answer` named by the run's newest `answered` event, or the loop's
owner while the loop has no outcome. Whether it is alive SHALL be judged by
the same check that decides whether the reaper returns the run
(`coding-loop/FR-381`). The `answered` event SHALL record the unit of the
answer's process. For an event that has no unit, the unit SHALL be read
from the cgroup of the pid when the event's host is this host.
`status --json` SHALL give the same fields in a `process` field of each
run, and SHALL give `null` there for a run that is not `running`.

#### Scenario: a live answer {#coding-loop/FR-674/S1}
- **GIVEN** a `running` task run whose loop ended `waiting` and whose newest `answered` event names unit `lagrange-answer-abc-1121-1300` and the pid and start time of a live process
- **WHEN** a person runs `mix lagrange.loop status`, and then `status --json`
- **THEN** the run's line ends with `(unit lagrange-answer-abc-1121-1300, pid <pid>, alive, last event <N>s ago)`, and its JSON `process` has that unit and pid, `alive: true` and a non-negative `last_event_s`

#### Scenario: a gone answer {#coding-loop/FR-674/S2}
- **GIVEN** the run of S1 whose `answered` event names no unit and a pid that does not exist
- **WHEN** a person runs `status` and `status --json`
- **THEN** the line ends with `(unit none, pid <pid>, not alive, last event <N>s ago)`, and its JSON `process` has that pid, `alive: false` and a `null` unit

#### Scenario: a run that is not running {#coding-loop/FR-674/S3}
- **GIVEN** a task run in state `waiting`
- **WHEN** a person runs `status` and `status --json`
- **THEN** its line shows no process, and its JSON `process` is `null`
