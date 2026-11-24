## ADDED Requirements

### Requirement: `deployment/FR-585` - a fleet row may hold agent work under its own account and slice

A fleet row SHALL accept `agents:` with `account`, `cpu_quota` (cores), `memory_max`, `seat_reserve` and `products`. `LagrangeHost.Fleet.derive/2` SHALL refuse an `agents:` product the row does not hold and an `account` equal to the row's owner. On a host whose row has `agents:`, the `loop_host` play SHALL create the account outside the owner's groups, install `lagrange-agents.slice` with `CPUWeight=20`, `CPUQuota` of `cpu_quota` times 100% and `MemoryMax` of `memory_max`, and SHALL leave the gate clones, the pass stores and the fleet and forward keys with no read or write permission for that account.

#### Scenario: the slice and account follow the row {#deployment/FR-585/S1}
- **GIVEN** a fleet with row `check-178` (role `:check`, products lagrange and resher) and `agents: [account: "agent", cpu_quota: 8, memory_max: "16G", seat_reserve: 2, products: ["lagrange"]]`
- **WHEN** the play's agent tasks run in a local play against scratch paths
- **THEN** the rendered `lagrange-agents.slice` holds `CPUWeight=20`, `CPUQuota=800%` and `MemoryMax=16G`, the account is not in the owner's groups, and the gate clone directory and `fleet.key` are not readable by the account

#### Scenario: a product the host does not hold is refused {#deployment/FR-585/S2}
- **GIVEN** the row of S1 with `agents: [products: ["axonn"]]`
- **WHEN** the fleet is derived
- **THEN** it returns an error naming row `check-178` and product `axonn`, and nothing is converged

### Requirement: `deployment/FR-586` - agent turns yield to gates on a shared host

On a host whose fleet row has role `:check` and `agents:`, the agent turn admission SHALL refuse a new turn, naming the reason, while fewer than `seat_reserve` gate seats are free, while a gate run waits in the host's heavy queue, while `/run/lagrange/agents-yield` is younger than 120 s, or while the five-minute load is at or over 1.0 per core. `lagrange-lane-gate` SHALL write `/run/lagrange/agents-yield` with its busy reason whenever it refuses a run as busy. A refusal SHALL NOT stop a running turn.

#### Scenario: a refused gate stops new agent turns {#deployment/FR-586/S1}
- **GIVEN** a stub host of 32 cores at five-minute load 20 with 3 free gate seats, and `lagrange-lane-gate` refusing a precommit as busy at its idle-core floor
- **WHEN** the agent admission is asked for a new turn 10 s later
- **THEN** it refuses with the lane gate's busy line, and admits again when the yield file is 121 s old and the seats and load allow

#### Scenario: the seat reserve binds {#deployment/FR-586/S2}
- **GIVEN** a stub host at five-minute load 5 on 32 cores, `seat_reserve` 2 and 1 free gate seat
- **WHEN** the agent admission is asked for a new turn
- **THEN** it refuses naming "1 free gate seat, 2 reserved"
