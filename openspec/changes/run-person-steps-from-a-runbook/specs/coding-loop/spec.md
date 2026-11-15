## ADDED Requirements

### Requirement: `coding-loop/FR-472` - person steps run from a runbook and stop at the first failure

`mix gatehouse.person RUNBOOK` SHALL run the steps of the file in order,
each of kind `commit`, `merge`, `push`, `prepush` or `check`, and SHALL
stop at the first step that exits non-zero without running a later one. It
SHALL log each step with its exit code, print one summary line, and exit
non-zero when it stopped. A `commit` step SHALL write its `Approved-By`
trailers in the last paragraph of the message. The command SHALL run under
the actor that started it and SHALL NOT permit a step that actor is
refused elsewhere.

#### Scenario: a refused check stops the push {#coding-loop/FR-472/S1}
- **GIVEN** a runbook of a `check` that exits 2, then a `push`
- **WHEN** the command runs
- **THEN** the push does not run, nothing reaches the remote, the log holds the check with exit 2, and the summary says it stopped at step 1

#### Scenario: every step passes {#coding-loop/FR-472/S2}
- **GIVEN** a runbook of a passing `check`, a `commit`, a `merge` and a `prepush`
- **WHEN** the command runs
- **THEN** each step is logged with exit 0 and the summary line reads `ok 4/4`

#### Scenario: trailers in one paragraph {#coding-loop/FR-472/S3}
- **GIVEN** a `commit` step with a body and an `Approved-By` trailer
- **WHEN** it runs
- **THEN** `git interpret-trailers --parse` on the commit message prints the trailer
