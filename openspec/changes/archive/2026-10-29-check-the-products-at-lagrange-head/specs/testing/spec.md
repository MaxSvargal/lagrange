## ADDED Requirements

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

Before a push to main, the gate SHALL build each product named in the
canary file against the Lagrange checkout being pushed, compile it with
warnings as errors and run its precommit gate, and SHALL report each
product's result with the Lagrange commit. A product's failure SHALL be
reported and SHALL NOT fail the push.

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the step prints that product, the failing step and the Lagrange commit, and the push proceeds

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit
- **THEN** the step prints an `ok` line per product
