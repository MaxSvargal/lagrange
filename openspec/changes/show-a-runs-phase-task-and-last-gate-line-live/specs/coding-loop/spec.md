## ADDED Requirements

### Requirement: `coding-loop/FR-2036` - a live run shows its phase, its task and the last line of its running check

The run's check SHALL write its output to its log while it runs, and the runner SHALL record the log path in a `check_started` event before the check's first output. `mix lagrange.loop status` SHALL show for each live run its phase (`turn`, `check`, `land` or `wait`), its current task id, and while a check runs the newest non-empty line of the check's log with the seconds since it was written; `status --json` SHALL carry the same fields. `mix lagrange.loop follow CHANGE --progress` SHALL print one line when the phase or the task changes, and the newest check line at most once every 10 seconds while it changes.

#### Scenario: a run inside its check {#coding-loop/FR-2036/S1}
- **GIVEN** a live fixture run on task 1.2 whose check has written `tier-unit 312/900` to its log 4 seconds ago
- **WHEN** `status --json` runs
- **THEN** the run's row holds phase `check`, task `1.2`, that line and an age of about 4 seconds

#### Scenario: the log is written as the check runs {#coding-loop/FR-2036/S2}
- **GIVEN** a fixture check that prints a line, sleeps, and prints a second line
- **WHEN** the check runs
- **THEN** the log named by `check_started` holds the first line before the second is printed

#### Scenario: follow prints changes only {#coding-loop/FR-2036/S3}
- **GIVEN** a fixture run that moves from `turn` to `check` and whose check writes 30 lines in 20 seconds
- **WHEN** `follow CHANGE --progress` runs
- **THEN** it prints one line for the phase change and at most three check lines
