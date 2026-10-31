## ADDED Requirements

### Requirement: `deployment/FR-089` — setup moves data before the contraction that needs it
When a pending platform migration is marked as a contraction, setup SHALL apply the pending migrations before it, then run the data moves it depends on, then apply it and the migrations after it. A move that fails SHALL leave the contraction and every migration after it unapplied, and setup SHALL report the move's message.

#### Scenario: the move sees the expansion applied and the contraction pending {#deployment/FR-089/S1}
- **GIVEN** three pending migrations: an expansion adding a column, a contraction removing another, and a later expansion
- **WHEN** setup migrates
- **THEN** the move runs while the added column exists and the removed one still does, and afterwards all three are applied

#### Scenario: a failed move applies nothing from the contraction on {#deployment/FR-089/S2}
- **GIVEN** the same three pending migrations
- **WHEN** the move answers an error naming a column and a row count
- **THEN** setup answers that error, only the first expansion is applied, and the contraction's column is still there

### Requirement: `deployment/FR-090` — a guarded contraction names its moves, and setup runs those
A contraction whose migration refuses on the data it finds SHALL name, in its own source, every data move that empties what it guards on, and the migration gate SHALL refuse a guarding contraction that names none. Setup SHALL run, before each pending contraction, the moves that contraction names and no others, and SHALL refuse a named move it cannot load before applying the contraction.

#### Scenario: setup runs the moves a pending contraction names {#deployment/FR-090/S1}
- **GIVEN** a pending contraction naming a move, and the product's setup passing no moves of its own
- **WHEN** setup migrates
- **THEN** the named move runs after the migrations before the contraction and before the contraction applies
- **AND** a pending contraction naming no move applies with no move run

#### Scenario: each contraction's move runs at its own place {#deployment/FR-090/S2}
- **GIVEN** two pending contractions, each naming a different move, with an expansion between them
- **WHEN** setup migrates
- **THEN** the first move runs before the first contraction, and the second runs after the expansion and before the second contraction

#### Scenario: a guarded contraction with no named move is refused {#deployment/FR-090/S3}
- **WHEN** a change adds a migration marked as a contraction that raises on the data it finds and names no move
- **THEN** the migration gate fails naming the migration
- **AND** the same migration naming its move passes

#### Scenario: a named move missing from the release stops setup before the contraction {#deployment/FR-090/S4}
- **GIVEN** a pending contraction naming a move module the release does not hold
- **WHEN** setup migrates
- **THEN** setup fails naming the module, and the contraction is not applied
