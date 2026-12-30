## ADDED Requirements

### Requirement: `landing/FR-014` - a step with no verdict is no red

A step of `mix gatehouse.hotfix.land` that ends because the host had no room for it, or because it was stopped by a deadline or a kill, SHALL say nothing of the tree. The landing SHALL then end with exit 75 and the step's output, push nothing, split no batch and name no branch red. A step SHALL wait for room as long as `LAGRANGE_MIX_MAX_WAIT_S` allows before it ends so. A finding of the base that could not be read SHALL count as no verdict and SHALL NOT be kept for a later landing.

#### Scenario: a busy host ends the batch whole {#landing/FR-014/S1}
- **GIVEN** a batch of green branches and a host with no room for the step that writes the Ash sections
- **WHEN** the batch lands, and lands again once there is room
- **THEN** the first landing ends with 75, names no branch red and leaves `main` as it was, and the second lands every branch

#### Scenario: no room while the branches are proved one by one {#landing/FR-014/S2}
- **GIVEN** a red batch, proved again branch by branch
- **WHEN** the host has no room for the step of one branch
- **THEN** the landing ends with 75 and names that branch red nowhere

#### Scenario: the base had no room {#landing/FR-014/S3}
- **GIVEN** a static step that is red on the tree and had no room on the base
- **WHEN** the checks run, and run again once the base can be read
- **THEN** the first run gives no verdict, and the second reads the base again
