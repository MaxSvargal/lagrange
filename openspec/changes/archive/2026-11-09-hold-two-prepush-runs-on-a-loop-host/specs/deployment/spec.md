## ADDED Requirements

### Requirement: `deployment/FR-259` - a loop account runs one prepush per seat

The `loop_host` play SHALL make `lagrange_loop_prepush_seats` (default 2) prepush clones per account, `~/prepush/<repo>` and `~/prepush/<repo>-N` from 2, each with the `server` remote, and write the count to `PREPUSH_SEATS`. `lagrange-prepush BRANCH [SHA]` SHALL run in the first seat without an active unit and record the seat, and with every seat busy SHALL refuse, name the running units and start nothing.

#### Scenario: the converge makes a clone per seat {#deployment/FR-259/S1}
- **WHEN** the play converges a repository marked `prepush` with two seats, twice
- **THEN** both clones exist with the `server` remote at the mirror, no third exists, and the second converge changes nothing

#### Scenario: a second run takes the second seat {#deployment/FR-259/S2}
- **WHEN** a unit is active in seat 1 and `lagrange-prepush` starts another branch
- **THEN** its unit runs in the second clone, the seat file says 2, and the first clone is untouched

### Requirement: `deployment/FR-261` - a prepush run can be cancelled

`lagrange-prepush --cancel SHORTSHA` SHALL stop an active unit and write exit code 130 to its exit file unless the unit wrote one, so `--wait` returns 130. A unit that is not active SHALL be refused.

#### Scenario: cancel stops the unit and wait returns {#deployment/FR-261/S1}
- **WHEN** a unit is active and `--cancel` names it, then `--wait` names it
- **THEN** the unit is stopped, the exit file holds 130 and `--wait` exits 130
