## ADDED Requirements

### Requirement: `platform/FR-277` - a product's framework pin is on the framework's main

`mix lagrange.upgrade <ref>` SHALL warn, naming the ref and the
framework's `main`, when `<ref>` is not reachable from the framework's
`origin/main`, and SHALL go on with the bump. A product that adds the
`framework_pin` step SHALL fail its `prepush` when the Lagrange ref its
`mix.lock` pins is not reachable from that `origin/main`, naming the ref
and the branches of the framework that hold it. The step SHALL pass for a
product whose pin is a path dependency.

#### Scenario: a bump to an unmerged branch warns {#platform/FR-277/S1}
- **GIVEN** a framework repository whose `origin/main` does not hold commit C, and a branch `fix/x` that does
- **WHEN** `mix lagrange.upgrade C --dry-run` runs
- **THEN** it prints a warning naming C and `main`, and exits 0

#### Scenario: prepush refuses an unmerged pin {#platform/FR-277/S2}
- **GIVEN** a product whose `mix.lock` pins C from S1
- **WHEN** the `framework_pin` step runs
- **THEN** it fails naming C and `fix/x`

#### Scenario: a pin on main, and a path pin {#platform/FR-277/S3}
- **GIVEN** a product pinned to a commit of `origin/main`, and another pinned by `path:`
- **WHEN** the `framework_pin` step runs for each
- **THEN** both pass
