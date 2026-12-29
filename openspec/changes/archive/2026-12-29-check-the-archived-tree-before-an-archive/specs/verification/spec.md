## MODIFIED Requirements

### Requirement: `verification/FR-1073` - a change says whether it can be archived

`mix gatehouse.openspec.archive_ready <change>` SHALL exit 0 only when:
every task of the change is ticked; `openspec validate --strict` passes
for it; each MODIFIED or REMOVED requirement title exists in the living
spec; no ADDED title exists there already; no SCR under the change is
undecided; `Gatehouse.OpenSpec.TaskLedger` finds no ticked task without
its required notes; and archiving the change in a throwaway copy of the
tree with `mix gatehouse.openspec.archive` leaves no scenario-link or
obligation-lock finding the current tree does not have. Otherwise it
SHALL exit 1 and print each reason. A MODIFIED title that an unarchived
change ADDs SHALL be reported naming that change as the one to archive
first. With `--verify` it SHALL also run the task `archive_ready:
[verify:]` names and fail on its non-zero exit; with no such setting
`--verify` SHALL fail saying so. It SHALL leave the working tree as it
found it.

#### Scenario: a ready change {#verification/FR-1073/S1}
- **WHEN** a fixture change has every task ticked with its notes, validates, and modifies a title the living spec holds
- **THEN** the task exits 0

#### Scenario: a title that is not there yet {#verification/FR-1073/S2}
- **GIVEN** change `b` modifies a requirement that unarchived change `a` adds
- **WHEN** the task runs for `b`
- **THEN** it exits 1 naming the title and `a` as the change to archive first

#### Scenario: verify with no grader set {#verification/FR-1073/S3}
- **WHEN** `--verify` runs with no `archive_ready: [verify:]` setting
- **THEN** it exits 1 saying no grader is set

#### Scenario: a scenario named only in a test title {#verification/FR-1073/S4}
- **GIVEN** a fully ticked fixture change that adds a scenario whose test names it in the test title and carries no `@tag scenario:`
- **WHEN** the task runs for it
- **THEN** it exits 1 with a reason naming the scenario as having no test keyed by it after the archive, and the working tree is unchanged

#### Scenario: the tree is already red {#verification/FR-1073/S5}
- **GIVEN** a living scenario with no test keyed by it, and a fully ticked fixture change whose own scenarios are all keyed
- **WHEN** the task runs for the change
- **THEN** it exits 0

## ADDED Requirements

### Requirement: `verification/FR-1301` - one command archives a change and its lock

`mix gatehouse.openspec.archive <change>` SHALL run `openspec archive
<change> --yes` and, when `lock:` is set, rewrite the obligation lock from
the living specs, and SHALL exit non-zero with the refusal and leave the
lock unwritten when the archive refuses. The loop's archive and the
reviewer's landing steps SHALL archive through it.

#### Scenario: the lock follows the archive {#verification/FR-1301/S1}
- **GIVEN** a fixture change that adds a requirement, under a project with `lock:` set
- **WHEN** the command runs for it
- **THEN** it exits 0, the requirement is in the living spec, and the lock has its row

#### Scenario: a refused archive {#verification/FR-1301/S2}
- **GIVEN** a fixture change that `openspec archive` refuses
- **WHEN** the command runs for it
- **THEN** it exits non-zero printing the refusal, and the lock file is unchanged
