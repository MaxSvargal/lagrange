## ADDED Requirements

### Requirement: `deployment/FR-1493` - the heavy slice holds the heavy runs the host admits

The `loop_host` role SHALL size `heavy.slice` from physical memory and the number of heavy runs the account admits, not from the prepush slice's ceilings, and SHALL mark the account's rootless Docker service so that systemd-oomd picks it after every unit in `heavy.slice`.

#### Scenario: two heavy runs fit under the throttle {#deployment/FR-1493/S1}
- **GIVEN** a loop host with 31 GB of memory and `lagrange_loop_heavy_runs` of 2
- **WHEN** the role renders `heavy.slice`
- **THEN** its `MemoryHigh` is at least 20G and its `MemoryMax` is above its `MemoryHigh` and below physical memory

#### Scenario: oomd spares the test databases {#deployment/FR-1493/S2}
- **GIVEN** a converged loop account
- **WHEN** the role writes the rootless Docker service's drop-in
- **THEN** the drop-in sets `ManagedOOMPreference=avoid`, and a second converge reports no change
