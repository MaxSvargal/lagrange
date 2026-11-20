## ADDED Requirements

### Requirement: `deployment/FR-439` - converge never caps the warm-slot pool below the host without a reason

The `loop_host` role SHALL compute, for each loop account, the warm-slot pool
size the host's cores and memory give with the default per-slot memory
(`coding-loop/FR-581`, `coding-loop/FR-582`). When an account row sets
`slots` below that size and names no `slots_reason`, the role SHALL fail
before any task changes the host, naming the account, the row's `slots`, the
derived size and the two ways out: drop `slots`, or set `slots_reason`. With
a `slots_reason`, the role SHALL write both `slots` and `slots_reason` into
the host profile, and `Lagrange.Loop.HostProfile` SHALL accept the key. A
row without `slots` SHALL write no `slots` key.

#### Scenario: a silent low cap is refused {#deployment/FR-439/S1}
- **GIVEN** a loop host with 16 cores and 32 GB and an account row with `slots: 4` and no `slots_reason`
- **WHEN** the converge runs
- **THEN** it fails before any changed task, naming the account, 4, the derived 16 and both ways out

#### Scenario: a cap with a reason is written {#deployment/FR-439/S2}
- **GIVEN** the host of S1 and an account row with `slots: 4` and `slots_reason: "shared with the staging build"`
- **WHEN** the converge runs
- **THEN** the host profile holds `slots: 4` and that `slots_reason`, and `mix lagrange.loop status` prints the reason beside the cap

#### Scenario: no cap, no key {#deployment/FR-439/S3}
- **GIVEN** the host of S1 and an account row without `slots`
- **WHEN** the converge runs
- **THEN** the host profile holds no `slots` key
