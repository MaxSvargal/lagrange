## ADDED Requirements

### Requirement: `testing/FR-1502` - a remote run is cancelled with its heavy run, and an attach outlives a dropped connection

`mix gatehouse.remote cancel ID` SHALL stop the remote run ID and every
process of its heavy run, remove its ticket and free its seat, so the next
ticket is admitted. `mix gatehouse.remote attach ID` SHALL reconnect after a
dropped connection, for up to ten minutes, and SHALL exit with the run's exit
code when the run ends, or with a distinct code when the run cannot be found.

#### Scenario: a cancelled run frees its seat {#testing/FR-1502/S1}
- **GIVEN** a heavy queue with a running ticket whose command started a child process, and a second ticket waiting
- **WHEN** the first run is cancelled
- **THEN** no process of the first run is left, its ticket is gone, and the second ticket is admitted

#### Scenario: an attach reconnects after a drop {#testing/FR-1502/S2}
- **GIVEN** an attach whose connection drops once while the run goes on
- **WHEN** the run later ends with exit code 1
- **THEN** the attach reconnects and exits 1
