## MODIFIED Requirements

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

Each product named in the canary file SHALL be built against a Lagrange
commit by fetching its dependencies and compiling it with warnings as
errors, stopping that product at the first of the two that fails. After a
clean compile it SHALL run the product's precommit gate and its test suite,
each whatever the other's result, and the result SHALL name every failed step
and the Lagrange commit. A product the canary file declares blocking SHALL be
built before a push to main against the checkout being pushed, and SHALL fail
the push when it fails or cannot be fetched. Every other product SHALL be
built by a host after the push lands, against the commit that landed
(`deployment/FR-418`), and reported there (`deployment/FR-419`); its failure
SHALL NOT fail or hold any push. The push gate (`mix prepush`) SHALL build,
fetch and run no product that is not blocking; besides the blocking builds,
the only canary check it keeps is the removed-package refusal
(`testing/FR-1043`).

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a non-blocking product fail to compile
- **THEN** the host's report prints that product, the failing step and the Lagrange commit, and no push is held

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the report holds an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the result names both the precommit's failed check and `test`, prints the tail of each output, and, for a non-blocking product, no push is held

#### Scenario: a blocking product fails the push {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched, in `mix prepush`
- **THEN** the `canary` step fails, naming the product, its step and the Lagrange commit

#### Scenario: a prepush builds only the blocking products {#testing/FR-295/S8}
- **GIVEN** a canary file naming one blocking product and two others, and a pushed range that removes no package
- **WHEN** the `canary` step of `mix prepush` runs
- **THEN** it builds the blocking product only, fetches, compiles and tests neither of the others, and runs no `mix` command in their directories

#### Scenario: the landed commit is built where it landed {#testing/FR-295/S9}
- **GIVEN** a landed commit, a blocking product, and a non-blocking product that fails
- **WHEN** `mix lagrange.canary --landed SHA --host` runs
- **THEN** it builds the non-blocking product in a detached worktree of that commit, does not build the blocking product, prints the product's line with the commit, and returns the failure to its caller without raising

#### Scenario: the push gate prints no landed-canary line {#testing/FR-295/S10}
- **GIVEN** an earlier landed commit whose canary failed
- **WHEN** `mix prepush` starts
- **THEN** it prints no canary line about that commit and reads no catch-ledger row for it
