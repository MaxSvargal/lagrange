## ADDED Requirements

### Requirement: `verification/FR-10453` - a tick holds only what its task gate proved

`task_ledger` SHALL refuse an agent's tick whose task line or notes hold a `{later:}` marker or a waits note. In the runner's task gate, which names its result file in `GATEHOUSE_TASK_GATE` (`{"passed": [PATH]}`), it SHALL refuse a tick whose cited `Caught-by:` file is not among the files that ran green; a result file that cannot be read SHALL count as none green. The runner's front check of a tick SHALL run the task's `Caught-by:` files and write the result file before the guards run.

#### Scenario: a Caught-by file the task gate ran green passes {#verification/FR-10453/S1}
- **GIVEN** a tick of 2.2 citing `Caught-by: test/a_test.exs:3`
- **WHEN** `task_ledger` runs with a result naming `test/a_test.exs`
- **THEN** it passes

#### Scenario: a Caught-by file the task gate did not run green is refused {#verification/FR-10453/S2}
- **GIVEN** the same tick
- **WHEN** `task_ledger` runs with a result naming another file, or with a result file that does not exist
- **THEN** it refuses, naming task 2.2 and `test/a_test.exs`; outside a task gate it passes

#### Scenario: a tick holding a later or waits note is refused {#verification/FR-10453/S3}
- **GIVEN** a tick of 2.2 marked `{later: live check}`, or one with the note `Waits on 2.1 landing.`
- **WHEN** `task_ledger` runs, in a task gate or out of one
- **THEN** it refuses, naming task 2.2

#### Scenario: the front check runs the Caught-by file and the tick closes {#verification/FR-10453/S4}
- **GIVEN** a coder turn that writes task 1.1's record citing `test/a_test.exs`
- **WHEN** the focused run of `test/a_test.exs` exits 0
- **THEN** the guards read a result naming it and task 1.1 closes

#### Scenario: a failed Caught-by file keeps the tick open {#verification/FR-10453/S5}
- **GIVEN** the same turn
- **WHEN** the focused run exits 1
- **THEN** the guards read an empty result, `task_ledger` refuses, and task 1.1 does not close
