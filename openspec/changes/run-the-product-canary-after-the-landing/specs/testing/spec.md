## MODIFIED Requirements

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

After a push to main lands, a host SHALL build each product named in the
canary file against the Lagrange commit that landed (`deployment/FR-418`).
It SHALL fetch the product's dependencies and compile it with warnings as
errors, and SHALL stop that product at the first of the two that fails.
After a clean compile it SHALL run the product's precommit gate and its test
suite, each whatever the other's result, and SHALL report each product's
result with every failed step and the Lagrange commit (`deployment/FR-419`).
A product's failure SHALL be reported and SHALL NOT fail or hold any push,
whether or not the canary file declares that product blocking. The push gate
(`mix prepush`) SHALL build, fetch and run no product; the only canary check
it keeps is the removed-package refusal (`testing/FR-1043`).

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the report prints that product, the failing step and the Lagrange commit, and no push is held

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the report holds an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the report names both the precommit's failed check and `test`, prints the tail of each output, and no push is held

#### Scenario: a blocking product is reported red {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched
- **THEN** the report names the product, its step and the Lagrange commit and marks the run red (`deployment/FR-419`); no push is held

#### Scenario: a prepush builds no product {#testing/FR-295/S5}
- **GIVEN** a canary file naming three products, one of them blocking, and a pushed range that removes no package
- **WHEN** the `canary` step of `mix prepush` runs
- **THEN** it fetches, compiles and tests none of them, runs no `mix` command in a product directory, and passes

#### Scenario: the landed commit is built where it landed {#testing/FR-295/S6}
- **GIVEN** a landed commit and a canary file naming a failing product
- **WHEN** `mix lagrange.canary --landed SHA --host` runs
- **THEN** it builds the products in a detached worktree of that commit, prints each product's line with the commit, and returns the failure to its caller without raising

#### Scenario: the push gate prints no landed-canary line {#testing/FR-295/S7}
- **GIVEN** an earlier landed commit whose canary failed
- **WHEN** `mix prepush` starts
- **THEN** it prints no canary line about that commit and reads no catch-ledger row for it
