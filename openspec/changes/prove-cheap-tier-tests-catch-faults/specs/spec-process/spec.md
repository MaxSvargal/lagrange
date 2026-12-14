## ADDED Requirements

### Requirement: `verification/FR-9149` - a Caught-by points at an assertion

When `Gatehouse.OpenSpec.TaskCommit` checks a ticked task's fault plan, it SHALL refuse the commit in either of these cases:
- `fault_in_test`: a `Fault-injection:` path lies under a `test/` directory;
- `caught_by_no_assertion`: the test of a `Caught-by:` line fails the check below, or its file does not parse.

The test named on a `Caught-by:` line SHALL be found in that file as a `test` whose own `@tag scenario:`, or whose enclosing `@describetag scenario:`, names the scenario id on that line. That test SHALL contain, in its body, a call to `assert`, `refute`, `assert_raise`, `assert_receive` or `assert_received`, or a call to a function that is defined in the same file or in a `test/support` module whose name ends in `Assertions` or `Case` and makes such a call.

The refusal SHALL name the task, the line and the fix.

#### Scenario: a setup-only test is refused {#verification/FR-9149/S1}
- **GIVEN** a ticked task whose `Caught-by:` names `test/a_test.exs -- x/FR-1/S1`, and in that file the test tagged `x/FR-1/S1` only calls fixtures and has no assertion
- **WHEN** the task commit runs
- **THEN** it is refused with `caught_by_no_assertion`, naming the task and the line

#### Scenario: a fault in a fixture is refused {#verification/FR-9149/S2}
- **GIVEN** a ticked task whose `Fault-injection:` names `test/support/fixtures.ex`
- **WHEN** the task commit runs
- **THEN** it is refused with `fault_in_test`

#### Scenario: an assertion through a Case helper passes {#verification/FR-9149/S3}
- **GIVEN** a test tagged with the scenario whose body calls `assert_posted(entry)`, defined in `test/support/ledger_case.ex` as a module `LedgerCase` that calls `assert`
- **WHEN** the task commit runs
- **THEN** the fault plan is accepted
