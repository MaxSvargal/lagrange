## ADDED Requirements

### Requirement: `testing/FR-1229` - protocol consolidation takes turns per build path

Every command of a checkout that moves or rewrites its consolidated
protocols SHALL do so only while it holds an exclusive lock on that build
path, which the operating system SHALL release when the process ends.
A command that waits for the lock SHALL print the holder's process id
when it has waited 5 seconds.

#### Scenario: eight commands at once {#testing/FR-1229/S1}
- **GIVEN** a fixture project with a path dependency and consolidated protocols
- **WHEN** eight OS processes run `mix run -e` against it at the same moment
- **THEN** every process exits 0 and the consolidated directory holds every protocol afterwards

#### Scenario: a holder that dies {#testing/FR-1229/S2}
- **GIVEN** a process killed while it holds the lock
- **WHEN** another command starts
- **THEN** it takes the lock without waiting for a timeout

### Requirement: `testing/FR-1230` - a build race is an environment end that runs once more

A gate step or loop check that fails with a file error on a path under a
build's consolidated protocols SHALL end `environment`, naming the path,
and SHALL run once more after the lock of `testing/FR-1229` is free.
A second failure SHALL be reported as the step's failure.

#### Scenario: a race then a pass {#testing/FR-1230/S1}
- **GIVEN** a step whose first run fails with a file error under `_build/dev/lib/app/consolidated/` and whose second run passes
- **WHEN** the gate runs it
- **THEN** the step passes and the run records one `environment` end naming the path

#### Scenario: a fault that stays {#testing/FR-1230/S2}
- **GIVEN** a step that fails with that error twice
- **WHEN** the gate runs it
- **THEN** the step fails with the second run's output
