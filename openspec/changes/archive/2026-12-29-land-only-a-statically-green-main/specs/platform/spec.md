## ADDED Requirements

### Requirement: `platform/FR-373` - the upgrade reads a product's sources only when a step applies, without a per-file timeout

`Lagrange.Product.Upgrade.run/5` SHALL read a product's sources only when an
upgrade step lies between the two refs, read them with bounded concurrency and
no per-file timeout, and on failure name every file that does not parse at once.

#### Scenario: no step applies {#platform/FR-373/S1}
- **GIVEN** a product with sources that do not parse and no step between the refs
- **WHEN** the upgrade runs
- **THEN** it reads no source and fails on nothing

#### Scenario: every unparseable file at once {#platform/FR-373/S2}
- **GIVEN** a product whose `lib/bad.ex` and `test/bad_test.exs` do not parse
- **WHEN** an upgrade step applies
- **THEN** the upgrade fails naming both files and not the good one
