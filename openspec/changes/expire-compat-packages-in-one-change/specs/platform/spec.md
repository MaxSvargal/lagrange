## ADDED Requirements

### Requirement: `platform/FR-125` — a pin bump moves a product off a removed package

When the refs cross the removal of a compatibility package, `mix lagrange.upgrade`
SHALL replace the product's dependency on it with dependencies on the
packages it re-exported that the product does not already list, and SHALL
drop the old line. Each new line SHALL take the dependency's options and
its path style from the product's other Lagrange lines.

#### Scenario: a product that lists the re-exported packages {#platform/FR-125/S1}
- **WHEN** a product names `lagrange_platform`, `lagrange_kernel`, `lagrange_billing` and `lagrange_storage`
- **THEN** after the upgrade its `mix.exs` lists the last three and not `lagrange_platform`

#### Scenario: a product missing one {#platform/FR-125/S2}
- **WHEN** a product names `lagrange_platform` and does not name `lagrange_billing`
- **THEN** the upgrade adds `lagrange_billing` in the product's path style and drops `lagrange_platform`

#### Scenario: a dry run {#platform/FR-125/S3}
- **WHEN** the upgrade runs with `--dry-run`
- **THEN** it prints the dependency edit and writes no file
