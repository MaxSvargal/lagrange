## ADDED Requirements

### Requirement: `deployment/FR-1596` - the test containers' slice outweighs the runs

On every account of a host that has lane-gate rows, the loop_host play SHALL write the user unit drop-in
`user.slice.d/10-lagrange.conf` with `CPUWeight` from the inventory key `lagrange_loop_container_cpu_weight`
(default 2000, above `heavy.slice`'s 1000), so the test databases of a rootless docker, which run in that slice,
get CPU before the runs they serve. When the file changes, the play SHALL reload the account's user manager. A host
with no lane-gate rows SHALL get no such file, and an empty key SHALL turn the setting off. A second converge SHALL
change nothing.

#### Scenario: a lane-gate host weighs the container slice above heavy.slice {#deployment/FR-1596/S1}
- **GIVEN** a host with one lane-gate row and the default key
- **WHEN** the play converges twice
- **THEN** `user.slice.d/10-lagrange.conf` holds `[Slice]` and `CPUWeight=2000`, which is above the `CPUWeight` of `heavy.slice`, and the second converge reports no change

#### Scenario: a host without test containers is left alone {#deployment/FR-1596/S2}
- **GIVEN** a host with no lane-gate row, and a host with the key set empty
- **WHEN** the play converges
- **THEN** neither writes `user.slice.d/10-lagrange.conf`
