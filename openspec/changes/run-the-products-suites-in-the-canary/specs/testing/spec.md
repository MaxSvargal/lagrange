## MODIFIED Requirements

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

Before a push to main, the gate SHALL build each product named in the
canary file against the Lagrange checkout being pushed. It SHALL fetch the
product's dependencies and compile it with warnings as errors, and SHALL
stop that product at the first of the two that fails. After a clean compile
it SHALL run the product's precommit gate and its test suite, each whatever
the other's result, and SHALL report each product's result with every
failed step and the Lagrange commit. A product's failure SHALL be reported
and SHALL NOT fail the push, unless the canary file declares that product
blocking, and except for a removed package that a product still names
(`testing/FR-1043`). A blocking product that fails, or that cannot be fetched, SHALL
fail the push.

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the step prints that product, the failing step and the Lagrange commit, and the push proceeds

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the step prints an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the step names both the precommit's failed check and `test`, prints the tail of each output, and the push proceeds

#### Scenario: a blocking product fails the push {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched
- **THEN** the step fails, naming the product, its step and the Lagrange commit
