Freeze reason: this replaces the hand-run renumbering agent of each wave.

## ADDED Requirements

### Requirement: `verification/FR-1031` - a draft's colliding ids are renumbered at the trial merge

When a lane's draft change holds a requirement id that the merged base
also holds for different text, the trial merge SHALL move the lane's id
to the next free id of its namespace in every file of that change and in
the lane's tests and contract draft, in one commit. An id of an approved
or archived change SHALL NOT be renumbered; the trial merge SHALL fail
naming it.

#### Scenario: a draft id taken on the base {#verification/FR-1031/S1}
- **GIVEN** a lane whose draft change adds `platform/FR-200` while the base has since added `platform/FR-200` in another change, and the next free id is `platform/FR-201`
- **WHEN** the trial merge runs
- **THEN** the lane's change, its tests and its contract draft name `platform/FR-201`, one commit holds the move, and `mix gatehouse.openspec.ids` reports 0 collisions

#### Scenario: an approved id taken {#verification/FR-1031/S2}
- **GIVEN** the collision of S1 where the lane's change has `status: approved`
- **WHEN** the trial merge runs
- **THEN** it fails, naming the id and both changes, and renumbers nothing
