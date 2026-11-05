## MODIFIED Requirements

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

Before a push to main, the gate SHALL build each product named in the
canary file against the Lagrange checkout being pushed, compile it with
warnings as errors and run its precommit gate, and SHALL report each
product's result with the Lagrange commit. A product's failure SHALL be
reported and SHALL NOT fail the push, except for a removed package that
a product still names (`testing/FR-1026`).

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the step prints that product, the failing step and the Lagrange commit, and the push proceeds

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit
- **THEN** the step prints an `ok` line per product

## ADDED Requirements

### Requirement: `testing/FR-1026` - a push to main that removes a package a product still names is refused

Before a push to main, when the pushed range deletes or renames a
directory under `packages/`, the gate SHALL read the `mix.exs` files of
each product in the canary file and SHALL refuse the push when one of
them names the removed package as a dependency. The refusal SHALL name
the product, the file and line, the package and the commit that removed
it. The check SHALL read the products' dependency lists without
building them. A product that cannot be fetched SHALL be reported as
unchecked and SHALL NOT refuse the push. A range that removes no
package SHALL skip the check.

#### Scenario: a removed package a product still names {#testing/FR-1026/S1}
- **GIVEN** a pushed range whose commit deletes `packages/lagrange_platform`, and a canary product whose `apps/app/mix.exs` lists `{:lagrange_platform, ...}`
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming the product, `apps/app/mix.exs` and its line, `lagrange_platform` and the commit

#### Scenario: no product names it {#testing/FR-1026/S2}
- **GIVEN** a pushed range that deletes a package no canary product lists
- **WHEN** the pre-push to main runs
- **THEN** the check passes and names the package as unused by every product

#### Scenario: a product out of reach {#testing/FR-1026/S3}
- **GIVEN** the range of S1 and a canary product that cannot be fetched
- **WHEN** the pre-push to main runs
- **THEN** that product is reported as unchecked, and the push is refused only for the products the check could read

### Requirement: `testing/FR-1027` - a change that breaks a product without a Breaking entry is named

When the canary reports a product failing at the pushed head, it SHALL
name each package that the pushed range changed whose `CHANGELOG.md`
gained no line under a `### Breaking` heading in that range. A failing
product with every changed package's Breaking entry present SHALL be
reported as before.

#### Scenario: a breaking change without its entry {#testing/FR-1027/S1}
- **GIVEN** a pushed range that changes `packages/gatehouse_openspec/lib` and adds no line under `### Breaking` in its `CHANGELOG.md`, and a canary product whose precommit fails at the head
- **WHEN** the canary runs
- **THEN** its report names `gatehouse_openspec` as missing a Breaking entry, beside the product's failing step

#### Scenario: the entry is there {#testing/FR-1027/S2}
- **GIVEN** the range of S1 adding a line under `### Breaking` in `packages/gatehouse_openspec/CHANGELOG.md`
- **WHEN** the canary runs
- **THEN** its report names the failing product and step, and no missing entry
