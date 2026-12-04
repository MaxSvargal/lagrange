## ADDED Requirements

### Requirement: `deployment/FR-1937` - a person's gate runs as the seats' owner

`lagrange-lane-gate REPO ...`, run by an account that has no
`~/.config/lagrange/lane-gate-REPO.env` and sets no
`LAGRANGE_LANE_GATE_CONF`, SHALL look for `lane-gate-REPO.env` under each
home's `.config/lagrange/`. For the first one it can read whose home's
account it may act as without a password, it SHALL run itself as that
account with the same arguments and standard input. With no such file or
right it SHALL refuse as an account with no seats is refused.

#### Scenario: an account that may act as the owner {#deployment/FR-1937/S1}
- **GIVEN** an account with no lane-gate settings of `demo` and the right to act as `seats`, whose home holds `lane-gate-demo.env`
- **WHEN** it runs `lagrange-lane-gate demo prepush --detach`
- **THEN** the gate runs again as `seats` with the arguments `demo prepush --detach`

#### Scenario: an account that may not {#deployment/FR-1937/S2}
- **GIVEN** the same host and an account with no right to act as `seats`
- **WHEN** it runs `lagrange-lane-gate demo prepush`
- **THEN** it exits 2 with "demo has no lane-gate seats on this host" and runs nothing as `seats`
