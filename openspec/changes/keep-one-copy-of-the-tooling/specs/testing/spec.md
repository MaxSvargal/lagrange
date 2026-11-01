## ADDED Requirements

### Requirement: `testing/FR-927` — a product's gate tooling does not copy the framework's

A product's gate SHALL fail when a file in its operations directory has the same path as a file the framework ships, unless a reason is recorded for that file.

#### Scenario: a copied file {#testing/FR-927/S1}
- **WHEN** a product's `ops` holds a module the framework also ships
- **THEN** the gate fails and names both

#### Scenario: product data {#testing/FR-927/S2}
- **WHEN** a product's `ops` holds only its own lanes data and baselines
- **THEN** the gate passes
