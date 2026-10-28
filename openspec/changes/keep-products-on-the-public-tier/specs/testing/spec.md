## ADDED Requirements

### Requirement: `testing/FR-293` — a product's references to internal framework modules only fall

The gate SHALL count the distinct framework modules a product names whose
tier is internal, and SHALL fail when the count exceeds the product's
committed ceiling, naming each new module and the file that names it. When
the count falls below the ceiling, the gate SHALL pass and print the lower
ceiling to commit.

#### Scenario: a new internal reference fails {#testing/FR-293/S1}
- **WHEN** a product file names an internal framework module not named before, raising the count above the ceiling
- **THEN** the gate fails naming that module and file

#### Scenario: a falling count passes {#testing/FR-293/S2}
- **WHEN** a product stops naming an internal module
- **THEN** the gate passes and prints the lower ceiling
