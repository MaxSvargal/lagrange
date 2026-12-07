## ADDED Requirements

### Requirement: `verification/FR-1402` - a read cell is decided by whether the actor sees the row

A read action's matrix cell (`verification/FR-1234`) SHALL be `allow` only when the cell's actor reads back the action's base row seeded in the cell's tenant, and `refuse` when the read is forbidden or does not return that row. A cell whose `Ash.can?` and read disagree SHALL fail, naming the cell and both answers.

#### Scenario: a filtered-out role reads as refused {#verification/FR-1402/S1}
- **GIVEN** a read policy that returns rows only to `:owner`
- **WHEN** the matrix runs with kinds `:owner` and `:viewer`
- **THEN** the `:viewer` read cell is `refuse` and the `:owner` cell is `allow`

#### Scenario: a check that allows a read that sees nothing fails {#verification/FR-1402/S2}
- **GIVEN** a read whose `Ash.can?` is true while a preparation filters out every row
- **WHEN** the matrix runs
- **THEN** the cell fails naming `Ash.can?` true and the row not returned
