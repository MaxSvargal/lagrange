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

## MODIFIED Requirements

### Requirement: `platform/FR-008` — the platform is a package below the engine and the products

Every context `ops/contexts.exs` places at layer `:l1` SHALL be compiled
from `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` or
`lagrange_resource`. None of those applications SHALL depend on an umbrella
app or on `:lagrange_engine`.

#### Scenario: the platform's modules belong to its package {#platform/FR-008/S1}
- **WHEN** the modules of the applications `:lagrange_kernel` and `:lagrange_billing` are listed
- **THEN** they include `Lagrange.Tenancy.Tenant`, `Lagrange.Accounts.User` and `Lagrange.Billing`, and the application `:axonn` lists none of them

#### Scenario: the package depends on nothing above it {#platform/FR-008/S2}
- **WHEN** the applications `:lagrange_kernel`, `:lagrange_billing`, `:lagrange_storage` and `:lagrange_resource` depend on are read
- **THEN** none of `:axonn`, `:axonn_web`, `:axonn_admin` or `:lagrange_engine` is among them
