## ADDED Requirements

### Requirement: `deployment/FR-580` - the host prepush helper asks the gate host before it takes a local heavy seat

`lagrange-prepush` SHALL enqueue every run through the heavy queue as a ticket of kind `prepush` that names the branch, the commit and the mirror, also when `PREPUSH_QUEUE` is empty. When the queue routes the ticket to a remote seat (`testing/FR-1347`, `testing/FR-1524`), the helper SHALL write the run's `prepush-SHORTSHA.log`, `.exit` and verdict row from the routed run, the log beginning with the route line and the verdict row naming the seat, so `lagrange-green` and `lagrange-prepush --wait` read it as a local run. A run of a branch whose commit does not contain the head of `main` SHALL stay here with the reason `the branch is behind main; the merge runs here`. A run that stays here, or that a seat refuses, SHALL run in the helper's own seat as today, with the reason as the first line of its log.

#### Scenario: a main run goes to the remote seat and its files are written {#deployment/FR-580/S1}
- **GIVEN** a loop host fixture with `PREPUSH_QUEUE` empty, a fake heavy queue that routes every `prepush` ticket to seat `check-178` and ends it with exit 0 and a log `lane-gate: seat 1 of lagrange runs tree T`
- **WHEN** `lagrange-prepush lagrange main SHA` runs
- **THEN** the enqueue carries `--kind prepush --branch main --sha SHA --repo MIRROR`, no `mix gatehouse.run prepush` runs on the host, `prepush-SHORTSHA.exit` holds 0, the log begins with the route line and holds the seat's line, and the verdict row is `green-full` with `seat: check-178`

#### Scenario: a branch behind main stays here and says why {#deployment/FR-580/S2}
- **GIVEN** the fixture of S1 and a branch whose commit does not contain the head of `main`
- **WHEN** `lagrange-prepush lagrange BRANCH SHA` runs
- **THEN** the ticket is not routable, the run takes the helper's seat and runs `mix gatehouse.run prepush` in its clone, and the log's first line is `route: local (the branch is behind main; the merge runs here)`

#### Scenario: a refused routed run falls back with its reason {#deployment/FR-580/S3}
- **GIVEN** the fixture of S1 with a seat that refuses the run with `lagrange-lane-gate: 8 idle cores of 32, below the floor of 10`
- **WHEN** `lagrange-prepush lagrange main SHA` runs
- **THEN** the run takes the helper's seat and runs here, and the log's first line is `route: check-178 refused the run (lagrange-lane-gate: 8 idle cores of 32, below the floor of 10); running here`
