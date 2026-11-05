## ADDED Requirements

### Requirement: `testing/FR-1009` — a fresh checkout's first test run has its dependencies

A product's `test`, `precommit` and `prepush` aliases SHALL each start by
fetching the dependencies of the alias's environment when the product's
`mix.lock` names a dependency the deps directory lacks, and SHALL fetch
nothing otherwise. A generated app SHALL get the step, and the kernel's
upgrade SHALL add it to an existing product's aliases.

#### Scenario: the first test run after a dev fetch {#testing/FR-1009/S1}
- **GIVEN** a product whose only path to `lazy_html` is a Lagrange package's `only: :test` declaration, in a checkout where only `mix deps.get` has run
- **WHEN** `mix test` runs
- **THEN** `lazy_html` is fetched and the suite runs, with no `MIX_ENV=test mix deps.get` by hand

#### Scenario: a complete checkout fetches nothing {#testing/FR-1009/S2}
- **WHEN** every dependency the lock names is in the deps directory and `mix test` runs
- **THEN** no fetch runs

#### Scenario: the bump adds the step {#testing/FR-1009/S3}
- **WHEN** the kernel's upgrade runs on a product whose `test`, `precommit` and `prepush` aliases lack the step
- **THEN** each alias starts with it, and a second run changes nothing
