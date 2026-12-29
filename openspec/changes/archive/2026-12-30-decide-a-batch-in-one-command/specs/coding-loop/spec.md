## ADDED Requirements

### Requirement: `coding-loop/FR-2163` - a runbook approves, instructs, rehearses and runs again

A runbook of `mix gatehouse.person` SHALL take `approve ARG...`, which runs `mix gatehouse.openspec.approve ARG... --commit`, and `instruct ARG...`, which runs `mix gatehouse.instruct ARG...`; both SHALL be refused for an `agent` or a `runner` before the first step. `--dry-run` SHALL run every step but `push` in a throwaway clone of the runbook's directory, uncommitted files included, and SHALL change nothing there. A step whose result the tree already holds SHALL be reported `skipped` and count as passed.

#### Scenario: approvals, a removal and a merge in one file {#coding-loop/FR-2163/S1}
- **GIVEN** a runbook with an `approve` of two changes, an `instruct` that removes a protected test and a `merge`
- **WHEN** a person runs it
- **THEN** each step exits 0 and the branch holds the three results in that order

#### Scenario: a rehearsal finds the red step {#coding-loop/FR-2163/S2}
- **GIVEN** a runbook whose third step would be refused
- **WHEN** it runs with `--dry-run`
- **THEN** it names step 3 with the refusal and the directory's files, index and refs read as before

#### Scenario: a second run goes on where the first stopped {#coding-loop/FR-2163/S3}
- **GIVEN** a runbook that stopped at its third step, whose cause is gone
- **WHEN** it runs again
- **THEN** the first two steps read `skipped`, the third runs, and no commit is made twice

#### Scenario: an agent cannot run them {#coding-loop/FR-2163/S4}
- **GIVEN** a runbook with a `check` before an `approve`
- **WHEN** an `agent` runs it
- **THEN** it is refused, names the step, and the `check` did not run
