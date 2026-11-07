## ADDED Requirements

### Requirement: `coding-loop/FR-219` - a detached start checks its plan first and starts a line once

`mix lagrange.loop run CHANGE... --detach` (`coding-loop/FR-008`) SHALL
first run, in the foreground, what `run CHANGE... --dry-run` runs and the
start's preflight (`coding-loop/FR-021`); a refusal SHALL print its
reasons, exit 1 and start no process. When a detached loop whose first
change is the same change is running from the same checkout, the command
SHALL print that loop's id, its log path and the log's last 5 lines,
exit 0 and start nothing. Otherwise it SHALL detach and print the new
loop's id and its log path, a file under the loop's root that the
detached run appends to and ends with its exit status.

#### Scenario: a refused dry run starts nothing {#coding-loop/FR-219/S1}
- **GIVEN** a change whose strict validation fails
- **WHEN** `mix lagrange.loop run C --detach` runs
- **THEN** it prints the validation reason, exits 1, and no detached loop exists afterwards

#### Scenario: the same line twice {#coding-loop/FR-219/S2}
- **GIVEN** a detached loop of `C` running from this checkout
- **WHEN** `mix lagrange.loop run C --detach` runs again
- **THEN** it prints the running loop's id, its log path and 5 log lines, exits 0, and exactly one loop of `C` runs

#### Scenario: a clean start {#coding-loop/FR-219/S3}
- **GIVEN** a change whose dry run and preflight pass
- **WHEN** `mix lagrange.loop run C --detach` runs
- **THEN** it prints a loop id and a log path and exits 0 while the loop goes on, and the log grows after the command has returned
