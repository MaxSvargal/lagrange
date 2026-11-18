## ADDED Requirements

### Requirement: `coding-loop/FR-550` - a recorded check is reused by any change on the same tree, base, environment and machine

Each `gate_run` event (`coding-loop/FR-265`) SHALL also record the
machine it ran on. Before it runs a gate, the runner SHALL look up the
newest `gate_run` of the repository on the same gate, tree, base commit,
environment fingerprint and machine, whichever change recorded it, and
SHALL apply the reuse rule of `coding-loop/FR-526` to it in place of
that requirement's lookup by change. A `gate_run` that records no
machine SHALL NOT be reused, and no check of a profile with a
`verify_host` SHALL be reused. The `check_reused` event SHALL name the
reused event and the change that recorded it.

#### Scenario: another change's red is reused {#coding-loop/FR-550/S1}
- **GIVEN** a red `gate_run` of change A on tree T, base B, fingerprint F and machine M, with exit 1
- **WHEN** a task of change B starts on T, B, F and M
- **THEN** the gate command is not run, a `check_reused` event names A's `gate_run` and change A, and the task's first prompt holds that check's findings

#### Scenario: another base runs the gate {#coding-loop/FR-550/S2}
- **GIVEN** a red `gate_run` of change A on T, base B1, F and M
- **WHEN** a task of change B starts on T, base B2, F and M
- **THEN** the gate runs

#### Scenario: another machine runs the gate {#coding-loop/FR-550/S3}
- **GIVEN** a red `gate_run` of change A on T, B and F recorded on machine M1
- **WHEN** a task of change B starts on T, B and F on machine M2
- **THEN** the gate runs

#### Scenario: an event from before the machine was recorded {#coding-loop/FR-550/S4}
- **GIVEN** a red `gate_run` of change A on T, B and F with no machine
- **WHEN** a task of change B starts on T, B and F
- **THEN** the gate runs, and its `gate_run` records the machine

#### Scenario: a verify host never reuses {#coding-loop/FR-550/S5}
- **GIVEN** a profile with a `verify_host` and a red `gate_run` on T, B, F and M
- **WHEN** a task of another change starts on T, B, F and M
- **THEN** the gate runs on the verify host

### Requirement: `coding-loop/FR-551` - a green on the same key stands for a task's start check

When the lookup of `coding-loop/FR-550` finds a `gate_run` that exited 0
with outcome `green`, the runner SHALL reuse it as the task's start
check, record a `check_reused` event and run no gate. A reused green
SHALL NOT stand for the check after a coder turn, and no reused check
SHALL stand for the finish gate the loop runs on a change whose tasks
all converged.

#### Scenario: another change's green is reused {#coding-loop/FR-551/S1}
- **GIVEN** a green `gate_run` of change A on T, B, F and M
- **WHEN** a task of change B starts on T, B, F and M
- **THEN** the gate command is not run, a `check_reused` event names A's `gate_run`, and the coder's turn starts with no finding

#### Scenario: the check after a turn runs the gate {#coding-loop/FR-551/S2}
- **GIVEN** a green `gate_run` of change A on T2, B, F and M, and a task of change B whose coder turn leaves tree T2
- **WHEN** the runner judges the turn
- **THEN** the gate runs on T2

#### Scenario: the finish gate still runs {#coding-loop/FR-551/S3}
- **GIVEN** a change whose every task converged on a lane head H, and a green `gate_run` of the finish gate by another change on H, B, F and M
- **WHEN** the loop finishes the change
- **THEN** the finish gate runs on H

#### Scenario: a capped or harness run is not a green {#coding-loop/FR-551/S4}
- **GIVEN** `gate_run` events on T, B, F and M that exited 75, or ended with outcome `harness`
- **WHEN** a task starts on T, B, F and M
- **THEN** the gate runs
