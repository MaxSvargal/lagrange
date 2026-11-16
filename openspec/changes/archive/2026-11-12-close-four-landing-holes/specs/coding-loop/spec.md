## ADDED Requirements

### Requirement: `coding-loop/FR-266` - landing rehearses every change whose rehearsal is missing or stale

`mix lagrange.land` SHALL rehearse, before its gates, each open change whose
`rehearsal.txt` is missing or records another tree of
`packages/lagrange_loop/lib` than the landing tree, the set the
`loop.rehearsal` step of `prepush` fails on, and commit each file written.

#### Scenario: a change with no rehearsal is rehearsed {#coding-loop/FR-266/S1}
- **GIVEN** an open change with no `rehearsal.txt`, and one whose file records another tree
- **WHEN** `mix lagrange.land` reaches its rehearsal step
- **THEN** both are rehearsed and a `rehearsal.txt` of each is committed before the gates run

### Requirement: `coding-loop/FR-267` - a task commit passes the test-integrity guard

`mix gatehouse.openspec.task_commit` SHALL run the `test_integrity` step as an
agent before it commits, and SHALL refuse, with the step's message and
nothing committed, when the step fails.

#### Scenario: a task commit that deletes assertions is refused {#coding-loop/FR-267/S1}
- **GIVEN** a staged diff that removes assertion lines from a test file and changes no more than the hook's rule allows
- **WHEN** `task_commit` runs
- **THEN** it exits non-zero with the `test_integrity` message and `HEAD` is unchanged
