## ADDED Requirements

### Requirement: `gates/FR-077` - a heavy run that did not finish is red

A gate run SHALL halt with a non-zero status when it receives SIGTERM. The heavy run client and `mix prepush` SHALL report a run green only when it printed its final step table and recorded a pass for its tree; any other end SHALL be red and SHALL name the run as stopped.

#### Scenario: a stopped run is red {#gates/FR-077/S1}
- **GIVEN** a routed heavy run whose gate receives SIGTERM before its last step
- **WHEN** the run ends
- **THEN** `mix prepush` exits non-zero and names the run as stopped

#### Scenario: an exit 0 without a result is red {#gates/FR-077/S2}
- **GIVEN** a routed heavy run whose transport exits 0 before the step table
- **WHEN** the client reads the end of the run
- **THEN** the run is red and no pass is recorded
