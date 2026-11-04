## ADDED Requirements

### Requirement: `platform/FR-108` — an upgrade carries the platform's versions into the product's locks

`mix lagrange.upgrade` SHALL move each dependency the product's lock shares with the new ref's lock up to the ref's version when the product's lock holds a lower version its requirement allows. It SHALL then regenerate the product's prebuilt dependency lock with that lock's writer when the product has one.

#### Scenario: a shared security bump {#platform/FR-108/S1}
- **GIVEN** a product locking ecto 3.14.2 and a new Lagrange ref locking ecto 3.14.3
- **WHEN** `mix lagrange.upgrade` moves the pin to that ref
- **THEN** the product's `mix.lock` and its prebuilt lock hold ecto 3.14.3, and `deps.audit` reports no ecto advisory

#### Scenario: the product is ahead {#platform/FR-108/S2}
- **GIVEN** a product locking a dependency above the new ref's version
- **WHEN** `mix lagrange.upgrade` runs
- **THEN** the product keeps its version

#### Scenario: the prebuilt lock after an upgrade {#platform/FR-108/S3}
- **GIVEN** a product with `docker/sandbox-prewarm`
- **WHEN** `mix lagrange.upgrade` finishes
- **THEN** `prewarm_lock` passes with no further command
