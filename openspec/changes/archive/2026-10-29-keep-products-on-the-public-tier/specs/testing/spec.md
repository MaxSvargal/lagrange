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

#### Scenario: a missing ceiling file fails with the count to commit {#testing/FR-293/S3}
- **WHEN** the gate runs in a product with no ceiling file at the given path
- **THEN** it fails naming the path and today's count

#### Scenario: a swap at equal count passes and names the new module {#testing/FR-293/S4}
- **WHEN** a product drops one internal reference and adds another in the same diff
- **THEN** the gate passes and prints the newly named module and its file

#### Scenario: the framework is found where the product's build finds it {#testing/FR-293/S5}
- **WHEN** a product points its Lagrange dependency at a path other than `deps/lagrange`, as axonn does with `LAGRANGE_PATH`
- **THEN** the gate reads module tiers from that path
