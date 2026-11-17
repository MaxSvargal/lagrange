## ADDED Requirements

### Requirement: `deployment/FR-422` - the loop host runs a routed tree and lends its queue

`lagrange-lane-gate REPO [GATE] < BUNDLE` SHALL take `GATE` as `precommit`
(the default, `deployment/FR-370` unchanged), `prepush` or `step:NAME`, and
SHALL run `mix prepush` or `mix gatehouse.step NAME --all` on the bundled
tree inside `mix gatehouse.heavy`, so the run takes the host's heavy seats
and its queue order (`testing/FR-1239`). Its exit SHALL be the gate's, and
its idle-core refusal (exit 75) SHALL use the host's load ceiling
(`testing/FR-1348`) for these gates. A repository with no
`lane-gate-REPO.env` SHALL be refused with exit 2, as today.

`lagrange-prepush` SHALL enqueue (`deployment/FR-386`) when the host's heavy
seats are full (`Gatehouse.HeavyRun.waits?/0`), not only when the product's
prepush seats are, so every waiting prepush is a queue ticket.

`mix gatehouse.heavy claim ID --by SEAT`, `renew ID --by SEAT` and `settle
ID --by SEAT --exit N < LOG` SHALL act on a queued, claimed and claimed
ticket respectively under the queue lock, and each SHALL exit 2 naming the
ticket's state for any other.

#### Scenario: a prepush from a bundle {#deployment/FR-422/S1}
- **GIVEN** a bundle of a lane's tree over a commit the mirror holds, and `lagrange-lane-gate lagrange prepush`
- **WHEN** it runs with a host heavy seat free
- **THEN** it prints the seat line, runs `mix prepush` on that tree inside a heavy seat, streams its output and exits with its status

#### Scenario: a full host enqueues {#deployment/FR-422/S2}
- **GIVEN** the host's heavy seats all held and the product's prepush seats free
- **WHEN** `lagrange-prepush B S` starts
- **THEN** it prints `queued ID` and exits 0, and `mix gatehouse.heavy status` lists the run

#### Scenario: claim and settle refuse the wrong state {#deployment/FR-422/S3}
- **GIVEN** an ended ticket
- **WHEN** `claim`, `renew` or `settle` names it
- **THEN** each exits 2 naming the state `ended`, and the ticket is unchanged
