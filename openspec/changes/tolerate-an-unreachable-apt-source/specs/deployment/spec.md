## ADDED Requirements

### Requirement: `deployment/FR-306` - an apt source that does not answer warns and does not stop the converge

Every apt refresh in the host roles SHALL be a task of its own that does not fail the run when a source is unreachable, and that is followed by a task that prints a warning naming the failed refresh and the module's message. The task that installs packages SHALL NOT refresh the index, and SHALL still fail when a package it names is not installable.

#### Scenario: no install task refreshes the index {#deployment/FR-306/S1}
- **GIVEN** the apt tasks of every host role
- **WHEN** a task installs or holds packages
- **THEN** it does not set `update_cache`, so a package missing after a failed refresh fails there

#### Scenario: a refresh that fails warns and the run goes on {#deployment/FR-306/S2}
- **GIVEN** a task with `update_cache: true`
- **WHEN** a source does not answer and the refresh fails
- **THEN** the task ignores the error, registers its result, and a following task prints the warning when that result failed, so the converge passes with the warning when the packages are present
