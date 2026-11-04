## ADDED Requirements

### Requirement: `testing/FR-1004` — a refactor is compared with the base on the suite's own calls

`mix gatehouse.behaviour --base REF` SHALL take the public functions the
diff against the base touches in `mutation: [sources:]`, run the tests
that reach their modules with a fixed `--seed` and `--max-cases 1`, twice
on a scratch worktree of the base and once on the working tree, and trace
those functions in each test's processes. It SHALL key each call by test,
function and call index, up to `max_calls` per function and test, and keep
its arguments and its result or raised error. It SHALL drop a call whose
two base runs differ, and a call whose arguments, result or error hold a
pid, reference, function or port. It SHALL fail naming each function
whose kept call's result or error differs on the working tree, with the
arguments and both outcomes, and print the counts of calls kept and
dropped by reason. It SHALL print each test's query count on the base and
the working tree where they differ, without failing on it. When
`GATEHOUSE_TRACE` names a trace file, `LagrangeTestKit.start/1` SHALL
attach the tracer.

#### Scenario: a refactor that keeps results {#testing/FR-1004/S1}
- **GIVEN** a diff that rewrites the body of `App.Price.total/2` with the same results
- **WHEN** the task runs
- **THEN** it passes and prints the calls kept

#### Scenario: a changed result {#testing/FR-1004/S2}
- **GIVEN** a diff that changes the rounding in `App.Price.total/2`
- **WHEN** the task runs
- **THEN** it fails naming the function, one call's arguments, and the base and new results

#### Scenario: a clock {#testing/FR-1004/S3}
- **GIVEN** a touched function whose result holds the current time
- **WHEN** the task runs
- **THEN** its calls are dropped as differing between base runs, and the counts say so

#### Scenario: more queries {#testing/FR-1004/S4}
- **GIVEN** a diff after which a test's touched function runs two queries where it ran one, with the same results
- **WHEN** the task runs
- **THEN** it passes and prints the test's query counts, one and two

#### Scenario: the kit attaches the tracer {#testing/FR-1004/S5}
- **WHEN** `LagrangeTestKit.start/1` runs with `GATEHOUSE_TRACE` set, and again with it unset
- **THEN** the first run traces the named functions into the file, and the second traces nothing

#### Scenario: a changed error {#testing/FR-1004/S6}
- **GIVEN** a diff after which `App.Price.total/2` raises `ArgumentError` where it raised `ArithmeticError`
- **WHEN** the task runs
- **THEN** it fails naming the function and both errors
