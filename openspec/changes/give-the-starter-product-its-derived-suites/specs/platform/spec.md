## ADDED Requirements

### Requirement: `platform/FR-379` — a generated product runs its own domains under the derived suites

A product `lagrange_kernel.install` generates SHALL hold the examples product, the test config and the derived-key lock its tests need to mount the domain suite, the access matrix and the laws of every domain its `ash_domains` names. A product that mounts the suites with neither an examples product nor an engine glue SHALL fail with a message that names the config row to add.

#### Scenario: a fresh product's domain is derived {#platform/FR-379/S1}
- **WHEN** the installer generates a product into an empty directory and its tests run
- **THEN** the run reports derived examples and access cells of the generated note, and passes

#### Scenario: a tenant leak in the generated domain is caught {#platform/FR-379/S2}
- **GIVEN** the product of S1 with its note no longer owned by a tenant
- **WHEN** its tests run
- **THEN** a derived example or the lock fails naming the note

#### Scenario: no examples product is named {#platform/FR-379/S3}
- **GIVEN** a product that mounts the derived suites with no examples product and no engine glue
- **WHEN** its tests run
- **THEN** the failure names the `config :lagrange_test_kit` row that names an examples product
