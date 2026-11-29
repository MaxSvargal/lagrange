## ADDED Requirements

### Requirement: `testing/FR-1446` - a remote gate run is started, attached to and asked from the workstation

`mix gatehouse.remote GATE [REF] [--seat NAME] [--detach]`, with GATE
`precommit`, `prepush` or `step:NAME`, SHALL bundle REF, by default the
clean HEAD and else the working tree as a commit, over the newest base the
seat's mirror holds, and send it to `lagrange-lane-gate REPO GATE` on the
seat NAME of `Gatehouse.HeavyRun.Remote.seats/1`, the first when no name is
given. Without `--detach` it SHALL stream the run and exit with its status;
with `--detach` it SHALL print the run's id and the command that attaches
to it, and exit 0, or exit with the seat's refusal.

`mix gatehouse.remote attach ID [--seat NAME]` SHALL stream the seat's
attach (`deployment/FR-483`) and exit with its status, and `mix
gatehouse.remote status ID [--seat NAME]` SHALL print the seat's state
line. When either reads a state line with `exit N`, it SHALL record a
verdict on the line's tree in `Gatehouse.Verdicts`, its `gate` the run's
gate, its `status` `ok` for exit 0 and `failed` otherwise, with the `seat`
and `run`, unless that run's verdict is already the tree's last of that
gate. A green prepush whose tree is the clean HEAD's SHALL also record the
HEAD's prepush pass. An attach whose `ssh` exits 255 SHALL print that the
run goes on, with the command to attach again, exit 255 and record nothing.

#### Scenario: a detach prints the run id {#testing/FR-1446/S1}
- **GIVEN** a lane with a handback seat whose `ssh` answers a `--detach` with the seat line and `lane-gate: run R1 of demo detached`
- **WHEN** `mix gatehouse.remote prepush --detach` runs
- **THEN** the seat was sent `lagrange-lane-gate demo prepush --detach` with a bundle on its stdin, and the task prints `R1` and `mix gatehouse.remote attach R1 --seat` naming the seat

#### Scenario: status of an ended run records its verdict once {#testing/FR-1446/S2}
- **GIVEN** a clean lane at HEAD whose seat answers `status R1` with `lane-gate: run R1 of demo, gate prepush, tree T, exit 0`, T the HEAD's tree
- **WHEN** `mix gatehouse.remote status R1` runs twice
- **THEN** `Gatehouse.Verdicts` holds one `prepush` row on T with status `ok`, run `R1`, and `mix gatehouse.passed prepush HEAD` passes

#### Scenario: a lost attach records nothing {#testing/FR-1446/S3}
- **GIVEN** a seat whose `ssh` prints the running state line of R1 and exits 255
- **WHEN** `mix gatehouse.remote attach R1` runs
- **THEN** it exits 255, names the run as going on with the attach command, and no verdict is recorded on the tree
