## ADDED Requirements

### Requirement: `deployment/FR-1517` — a repository's running gates are cancelled by one call

`lagrange-lane-gate REPO cancel`, with no run id, SHALL end every gate of REPO running on the host: it SHALL cancel the heavy tickets the held seats' logs name as queued, tell each held seat's entry to stop so that its client ends with the line `lane-gate: cancelled` and a non-zero exit, stop the seat and `gatehouse-heavy-*` units still active, print `lane-gate: stopped UNIT` for each, and exit 0. With nothing running it SHALL print `lane-gate: nothing to cancel` and exit 0.

#### Scenario: a running gate is cancelled {#deployment/FR-1517/S1}
- **WHEN** a client waits on a seat's gate and `lagrange-lane-gate REPO cancel` runs
- **THEN** the call prints the seat unit it stopped and exits 0, and the client prints `lane-gate: cancelled` and exits 130

#### Scenario: nothing runs {#deployment/FR-1517/S2}
- **WHEN** `lagrange-lane-gate REPO cancel` runs with every seat free
- **THEN** it prints `lane-gate: nothing to cancel` and exits 0
