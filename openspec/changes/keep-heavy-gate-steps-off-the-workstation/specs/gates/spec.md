## ADDED Requirements

### Requirement: `testing/FR-1447` - a workstation seat runs only its light steps and sends the rest to the loop host

When the seat's settings name `heavy: [local_steps: STEPS]` and `.gatehouse.exs` names a handback host, `mix precommit` SHALL run only STEPS locally and, when they pass, SHALL run every other step on the handback host on the same working tree at once, through the host path of `testing/FR-1247` and without waiting for a local slot or a load trigger, and SHALL write one verdict for the tree only when both halves pass. A heavy run started from that seat SHALL be routed only to remote seats. When the host cannot be reached the run SHALL go on locally after one line naming the host and the error. `GATEHOUSE_LOCAL_ONLY=1` SHALL keep every step local. Without `local_steps` behaviour SHALL be unchanged.

#### Scenario: only compile and format run locally {#testing/FR-1447/S1}
- **GIVEN** `local_steps: [:compile, :format]`, a handback host stub, and a machine whose load is under its cores
- **WHEN** `mix precommit` runs
- **THEN** compile and format ran locally, every other step ran on the host stub, and one green verdict for the tree is written

#### Scenario: an unreachable host runs locally and says so {#testing/FR-1447/S2}
- **GIVEN** the settings of S1 and an `ssh` stub that exits 255
- **WHEN** `mix precommit` runs
- **THEN** it prints the line naming the host and the error and runs every step locally

#### Scenario: a heavy run skips the local seat {#testing/FR-1447/S3}
- **GIVEN** the settings of S1, a local seat with the shortest expected finish and one remote seat
- **WHEN** a heavy run is routed
- **THEN** it goes to the remote seat
