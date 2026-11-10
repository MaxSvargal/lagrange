## ADDED Requirements

### Requirement: `testing/FR-1131` - the keyless full run runs the heavy tier from scratch

The keyless full run of `gates/FR-010` SHALL run every `integration_docker` file of every gate lane, not only the Molecule files, and SHALL run them from scratch: on images built with no cache and no baked layer (`testing/FR-1090`), with clusters created at run time, with no fact cache, with the SSH settings the host converge uses, and with every replay `testing/FR-1122` moved out of a scenario. A file that passes in a gate run and fails in the full run SHALL be a contradicted pass as `gates/FR-013` says, and its report SHALL name which of these settings the full run used.

#### Scenario: a fault only a from-scratch run shows {#testing/FR-1131/S1}
- **GIVEN** a fake heavy-tier file that passes on a baked image and fails on a bare one, recorded passing, and a head with no full-run note
- **WHEN** the full run runs
- **THEN** it reports the file as a contradicted pass naming the bare image, and its pass is gone from the store

#### Scenario: the container drills are in it {#testing/FR-1131/S2}
- **GIVEN** the backups container test recorded passing and a head with no full-run note
- **WHEN** the full run runs
- **THEN** the backups container test runs, with a pre-created cluster in neither image nor run
