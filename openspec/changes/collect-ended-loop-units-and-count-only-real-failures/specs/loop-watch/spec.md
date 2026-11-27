## ADDED Requirements

### Requirement: `coding-loop/FR-662` - loop units end by their outcome and the watch collects them

Every unit Lagrange starts for a loop run or an answer SHALL be started with `--collect`, `SuccessExitStatus=10 12 16` and the reap `ExecStopPost`, and `mix lagrange.loop run` and `answer` SHALL take `--unit` to start in such a unit. On each tick the watch SHALL list failed `lagrange-loop-*`, `lagrange-answer-*` and `lagrange-prepush-*` user units with no live process, SHALL record for each its unit, exit code, outcome name or `crash`, and run, and SHALL then reset it. A unit with a live process SHALL be left alone. The status's failed-unit count SHALL count only exits other than the outcome codes.

#### Scenario: a waiting answer unit ends clean {#coding-loop/FR-662/S1}
- **GIVEN** a stub `systemd-run` recording its arguments
- **WHEN** `mix lagrange.loop answer r1 continue --unit` starts
- **THEN** the arguments hold `--collect`, `SuccessExitStatus=10 12 16` and the reap

#### Scenario: an ended unit is recorded and reset {#coding-loop/FR-662/S2}
- **GIVEN** a stub `systemctl` that lists failed `lagrange-answer-8e4b99c8.service` with main pid 0 and exit 12, and failed `lagrange-loop-f7b87c9b.service` with exit 1
- **WHEN** the watch ticks
- **THEN** it records `stalled` for the first and `crash` for the second, runs `reset-failed` on both, and the status counts one failed unit

#### Scenario: a live unit is left alone {#coding-loop/FR-662/S3}
- **GIVEN** a failed-listed unit whose main pid is live
- **WHEN** the watch ticks
- **THEN** no `reset-failed` runs for it
