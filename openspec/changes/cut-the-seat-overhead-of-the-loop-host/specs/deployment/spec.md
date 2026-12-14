## ADDED Requirements

### Requirement: `deployment/FR-9171` - a claim takes a free seat on the bundle's lock first

A lane-gate claim SHALL take, among the free seats, first one whose clone is on the bundle's base and whose `deps/.lock-hash` is the blob of the bundle's `mix.lock`; then one on that lock alone; then one on the base alone (`deployment/FR-1681`); then the first free seat. A bundle with no `mix.lock` SHALL skip the lock test.

#### Scenario: the seat on the bundle's lock {#deployment/FR-9171/S1}
- **GIVEN** two free seats on the bundle's base, the second one's `deps/.lock-hash` the blob of the bundle's `mix.lock` and the first one's absent
- **WHEN** a precommit is claimed
- **THEN** it runs on seat 2

### Requirement: `deployment/FR-9173` - a lane-gate run's VMs share the host's cores by its weight

A lane-gate run SHALL start with `GATEHOUSE_BUDGET_CORES` the cores the entry counts and `GATEHOUSE_RUN_WEIGHT` the light weight of `lagrange_loop_lane_gate_budget` for a light gate and its heavy weight otherwise, so its VMs take the share `testing/FR-1478` and `testing/FR-1284` give. The `loop_host` role SHALL write both weights into `lane-gate-REPO.env`. A row's own environment SHALL come after them and win.

#### Scenario: a precommit gets the light weight {#deployment/FR-9173/S1}
- **GIVEN** the role's default budget, light weight 4 and heavy weight 13
- **WHEN** a precommit runs
- **THEN** `lane-gate-REPO.env` holds both weights and the gate sees `GATEHOUSE_RUN_WEIGHT=4` and a positive `GATEHOUSE_BUDGET_CORES`
