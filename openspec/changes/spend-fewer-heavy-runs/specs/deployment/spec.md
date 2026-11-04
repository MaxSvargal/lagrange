## ADDED Requirements

### Requirement: `deployment/FR-226` — a package scenario rehearses from the platform checkout

`lagrange_host` SHALL ship a demo product root. `mix host.rehearse NAME` run in a directory without `ops/host.exs` SHALL load that root and run `NAME` as a scenario when a package keeps one by that name. A name that is no scenario SHALL be rehearsed as a fixture, as before. A directory with `ops/host.exs` SHALL keep its own root.

#### Scenario: a package scenario from the Lagrange checkout {#deployment/FR-226/S1}
- **GIVEN** the Lagrange checkout, with no `ops/host.exs` at its root
- **WHEN** `mix host.rehearse cohost` runs
- **THEN** it runs the package's `cohost` scenario against the demo root

#### Scenario: a fixture name {#deployment/FR-226/S2}
- **GIVEN** the Lagrange checkout
- **WHEN** `mix host.rehearse` runs with a fixture's name that is no scenario
- **THEN** it rehearses that fixture as before

#### Scenario: a product root {#deployment/FR-226/S3}
- **GIVEN** a product checkout with `ops/host.exs` and a scenario of its own named `cohost`
- **WHEN** `mix host.rehearse cohost` runs there
- **THEN** it runs the product's scenario against the product's root
