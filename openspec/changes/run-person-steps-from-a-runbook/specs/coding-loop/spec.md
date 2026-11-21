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

### Requirement: `coding-loop/FR-686` - a person step enters the queue only through approval

`mix gatehouse.person queue add RUNBOOK` SHALL put the runbook in the queue's `pending/`. `mix gatehouse.person queue approve NAME` SHALL refuse under the actor `agent` or `runner` and leave the item pending; under any other actor it SHALL move the item to `approved/` under the next sequence number and write a marker beside it holding the runbook's sha256, the actor and the time.

#### Scenario: an agent cannot approve {#coding-loop/FR-686/S1}
- **GIVEN** a pending runbook
- **WHEN** `queue approve` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it exits non-zero, the runbook stays in `pending/`, and no marker exists

#### Scenario: the orchestrator approves {#coding-loop/FR-686/S2}
- **GIVEN** a pending runbook
- **WHEN** `queue approve` runs with `GATEHOUSE_ACTOR=orchestrator`
- **THEN** the runbook is in `approved/` as `000001-NAME`, and its marker holds the file's sha256 and `by: orchestrator`

### Requirement: `coding-loop/FR-687` - one runner runs each approved step once

`mix gatehouse.person queue run` SHALL exit at once while another runner holds the queue. It SHALL take the approved items in sequence order, refuse an item without a marker or whose sha256 differs from its marker by moving it to `refused/` with the reason and running none of its steps, and move every other item to `done/` before running it as a person (`coding-loop/FR-472`), recording its exit, output and start and end times there. An item found in `done/` with the state `running` SHALL be marked `lost` and SHALL NOT run again.

#### Scenario: an unapproved or changed item does not run {#coding-loop/FR-687/S1}
- **GIVEN** in `approved/` a runbook without a marker and a runbook edited after its marker was written, each a `check` that writes a file
- **WHEN** the runner runs
- **THEN** both are in `refused/` with a reason, and neither file exists

#### Scenario: items run in order, once {#coding-loop/FR-687/S2}
- **GIVEN** two approved runbooks whose `check` steps append their names to one file
- **WHEN** the runner runs twice
- **THEN** the file holds the two names once each in sequence order, and each item in `done/` records exit 0 and its output

#### Scenario: a second runner does not run {#coding-loop/FR-687/S3}
- **GIVEN** a runner holding the queue's lock and one approved runbook
- **WHEN** a second runner starts
- **THEN** it exits 0 saying another runner holds it, and the runbook is still in `approved/`
