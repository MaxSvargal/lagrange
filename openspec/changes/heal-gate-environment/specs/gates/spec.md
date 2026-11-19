## ADDED Requirements

### Requirement: `testing/FR-1377` - a heavy run reclaims unused Docker disk before it refuses

When the Docker VM's free disk is below the floor of `testing/FR-945`, the
heavy run SHALL first run `docker container prune -f`,
`docker builder prune -f` and `docker image prune -f`, print one
`heavy run:` line naming the space each freed, read the free disk again,
and refuse as `testing/FR-945` only when it is still below the floor. It
SHALL NOT remove volumes or tagged images. With
`heavy_run: [docker_reclaim: false]` in `.gatehouse.exs` it SHALL refuse
without reclaiming.

#### Scenario: reclaiming lifts the disk above the floor {#testing/FR-1377/S1}
- **GIVEN** a probe reading 1.9 GB free before the reclaim and 8.8 GB after it
- **WHEN** a `prepush` heavy run starts
- **THEN** it prints the reclaim line, runs its steps, and prints no refusal

#### Scenario: still below the floor after the reclaim {#testing/FR-1377/S2}
- **GIVEN** a probe reading 807 MB free before and after the reclaim
- **WHEN** a `prepush` heavy run starts
- **THEN** it prints the reclaim line, refuses with the message of `testing/FR-945/S1`, and runs no step

#### Scenario: reclaiming turned off {#testing/FR-1377/S3}
- **GIVEN** `heavy_run: [docker_reclaim: false]` and a probe reading 807 MB free
- **WHEN** a `prepush` heavy run starts
- **THEN** it runs no prune command and refuses as `testing/FR-945/S1`
