## ADDED Requirements

### Requirement: `deployment/FR-396` — the platform and its databases hold small swap bounds

The platform's serving slice and the platform database SHALL each hold a
swap bound of one thirty-second of the host's memory, the tenants database
one sixteenth, and the sandbox slice one eighth, all derived in the
`deployment/FR-017` budget. Provisioning SHALL refuse a budget whose swap
bounds, together with the bounds other products' slices already hold on
the same host, exceed the host's swap, naming each bound and the swap
size, and change no unit. A unit already holding more swap than its new
bound SHALL be left running: the role SHALL reload systemd and SHALL NOT
restart it.

#### Scenario: the bounds are written from the host's memory {#deployment/FR-396/S1}
- **GIVEN** a host with 7941 MB of memory and 8192 MB of swap
- **WHEN** provisioning renders the memory drop-ins
- **THEN** the serving slice and the platform cluster carry `MemorySwapMax=248M`, the tenants cluster `MemorySwapMax=496M`, and the sandbox slice `MemorySwapMax=992M`

#### Scenario: bounds larger than the swap are refused {#deployment/FR-396/S2}
- **GIVEN** a host with 7941 MB of memory and 1024 MB of swap
- **WHEN** provisioning runs in `--check`
- **THEN** it reports failure naming the four bounds and the 1024 MB of swap, and changes no unit

#### Scenario: a co-hosted product's bound counts toward the sum {#deployment/FR-396/S4}
- **GIVEN** a host with 7941 MB of memory and 2048 MB of swap, and another product's slice already holding `MemorySwapMax=248M`
- **WHEN** provisioning runs in `--check`
- **THEN** it reports failure naming five bounds, 2232 MB together, and the 2048 MB of swap; without the other product's slice the same host passes

#### Scenario: a unit over its new bound keeps running {#deployment/FR-396/S3}
- **GIVEN** a platform cluster holding 930 MB of swap
- **WHEN** provisioning lowers its bound to 248 MB
- **THEN** the drop-in carries `MemorySwapMax=248M`, the change notifies a systemd reload, and no task or handler restarts the cluster
