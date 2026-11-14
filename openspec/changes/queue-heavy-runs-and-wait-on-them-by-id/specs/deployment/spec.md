## ADDED Requirements

### Requirement: `deployment/FR-386` - a start with every seat busy queues and returns its id

When every seat of `PREPUSH_SEATS` is held, `lagrange-prepush` SHALL enqueue the run through `mix gatehouse.heavy enqueue` with the branch and the sha, print `queued <id>` and exit 0, and SHALL NOT refuse. `lagrange-prepush --wait ID` SHALL accept a queued or running id and return what `mix gatehouse.heavy wait ID` returns. A start of a branch other than `main` SHALL end each queued run of the same branch whose sha is an ancestor of the new sha with state `superseded`, and a `wait` on it SHALL return exit 130 with `superseded by <short>` in its log. A queued run of `main` SHALL never be superseded. The binding of seats by `deployment/FR-317` stays: a queued run holds no seat.

#### Scenario: a busy seat enqueues {#deployment/FR-386/S1}
- **GIVEN** `PREPUSH_SEATS=2` and two active prepush units
- **WHEN** a third start arrives
- **THEN** it exits 0 printing `queued <id>`, no `all 2 seats` refusal is printed, and no third unit runs until a seat frees

#### Scenario: wait on a queued id {#deployment/FR-386/S2}
- **GIVEN** a queued run whose predecessor then ends green and the run then ends red with exit 3
- **WHEN** `lagrange-prepush --wait <id>` runs before the run was admitted
- **THEN** it returns when the run ends, exits 3 and prints the log tail

#### Scenario: a newer sha supersedes a queued older one {#deployment/FR-386/S3}
- **GIVEN** a queued run of a commit on branch `lane` and the seats still busy
- **WHEN** a start arrives for a descendant commit of `lane`
- **THEN** the older run is `superseded`, `wait` on it exits 130 with `superseded by <short>`, and the new run is queued

#### Scenario: main and siblings are left alone {#deployment/FR-386/S4}
- **GIVEN** a queued run of a commit on `main` and a queued run of a commit on `lane`
- **WHEN** a start arrives for a descendant of the `main` commit and another for a sibling commit of `lane`
- **THEN** neither queued run is superseded
