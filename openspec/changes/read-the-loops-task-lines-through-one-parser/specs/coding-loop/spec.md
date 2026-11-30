## ADDED Requirements

### Requirement: `coding-loop/FR-1981` - the loop reads every task line through the one reader

The runner's settle pass, the steward's ask rules and the blocked check SHALL read `tasks.md` lines through `Gatehouse.OpenSpec.Tasks.line/1`, and each SHALL count a `- [~]` task, at any indent, as open. `packages/lagrange_loop/lib` SHALL hold no other regex that matches a task line.

#### Scenario: an ask on an in-progress task is not closed as stale {#coding-loop/FR-1981/S1}
- **GIVEN** an open ask of task 2.1 of change `c`, and a base where `c`'s `tasks.md` holds `- [~] 2.1 ...`
- **WHEN** the settle pass classifies the ask
- **THEN** the ask is not closed, and no reason "is no longer a task" is written

#### Scenario: an in-progress earlier task keeps a waiting task waiting {#coding-loop/FR-1981/S2}
- **GIVEN** an ask "blocked: task 2.2: needs 2.1" and a main where 2.1 is `- [~]`
- **WHEN** the steward's `waits_on_task` rule answers it
- **THEN** the answer says task 2.1 is still open on main

#### Scenario: a change with an in-progress task is not landed {#coding-loop/FR-1981/S3}
- **GIVEN** a base whose `tasks.md` of `c` ticks 1.1 and holds `- [~] 1.2`
- **WHEN** the blocked check asks whether `c` landed
- **THEN** it answers no
