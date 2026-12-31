# coding-loop delta

## ADDED Requirements

### Requirement: `coding-loop/FR-12494` - a host turns its loops to the tasks' own tests

A host profile SHALL accept `task_gate: :async` or `task_gate: :end` and refuse another value by the key's name. With `task_gate: :end` in the profile, a loop of the host whose repository keeps the default `task_gate:` SHALL run in the mode `:end` (`coding-loop/FR-2145`); the finish gate and a mode the repository names stay as they are. The `loop_host` role SHALL write the row's `task_gate` into the profile and leave the key out for a row without it.

#### Scenario: the profile's mode stands over the default {#coding-loop/FR-12494/S1}
- **GIVEN** a repository without a `task_gate:` and a host profile with `task_gate: :end`
- **WHEN** a loop reads its settings
- **THEN** its task gate is `:end` and its finish gate is unchanged

#### Scenario: the repository's mode wins {#coding-loop/FR-12494/S2}
- **GIVEN** a repository with `task_gate: :sync` and a host profile with `task_gate: :end`
- **WHEN** a loop reads its settings
- **THEN** its task gate is `:sync`

#### Scenario: another value is refused {#coding-loop/FR-12494/S3}
- **GIVEN** a host profile with `task_gate: :never`
- **WHEN** the profile loads
- **THEN** it is refused with the key's name

#### Scenario: the inventory row reaches the profile {#coding-loop/FR-12494/S4}
- **GIVEN** a loop account's inventory row with `task_gate: end`
- **WHEN** the role writes the host profile
- **THEN** the profile holds `task_gate: :end`, and a row without the key leaves it out

### Requirement: `coding-loop/FR-12495` - a task without a command runs its own test files

Under `task_gate: :end` a task whose Verify text holds no `mix test` command SHALL be checked by one `mix lagrange.focus` run of the test files its text names in front of its records and the test files its turn changed, those that exist. A red run SHALL block the task's commit with the command and the tail of its output. A run without a verdict, for want of a seat (exit 75) or a focused run past its ten minutes, SHALL block no task and be logged: the finish gate judges the head.

#### Scenario: named and changed test files run {#coding-loop/FR-12495/S1}
- **GIVEN** a task that names one existing and one missing test file and a turn that added a third
- **WHEN** the task is checked
- **THEN** one focused run holds the existing and the added file

#### Scenario: red blocks, no verdict does not {#coding-loop/FR-12495/S2}
- **GIVEN** a task that names a test file
- **WHEN** its run ends red, and again for want of a seat
- **THEN** the red one blocks the commit with its output and the other does not

#### Scenario: a Verify command stands on its own {#coding-loop/FR-12495/S3}
- **GIVEN** a task with a `mix test` command after Verify that names another test file beside it
- **WHEN** the task is checked
- **THEN** only the command runs
