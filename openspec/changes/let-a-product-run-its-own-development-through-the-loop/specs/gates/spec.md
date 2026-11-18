## ADDED Requirements

### Requirement: `gates/FR-061` - the product preset runs the platform's checks with the product's settings

The `:product` preset SHALL run the platform checks `readonly`,
`ceilings`, `text`, `ash_sync`, `approve` and `contract_verify`, each
with the options its configuration key in `.gatehouse.exs` gives, and
SHALL run each check of the packs `gates: [packs:]` names on the rung its
metadata declares. A product's ceilings SHALL be ledger declarations of
the checks that measure them, so they are bookkeeping kinds like the
platform's. A pack check whose id equals a platform check's id SHALL fail
registry build naming both modules.

#### Scenario: the platform checks run with product options {#gates/FR-061/S1}
- **GIVEN** a fixture product with `gates: [preset: :product, packs: [AcmeGates]]`, `readonly:` paths, a `text: [forbid:]` rule and an `AcmeGates` check of its own
- **WHEN** `mix gatehouse.run precommit --explain` runs
- **THEN** the plan lists `readonly`, `ceilings`, `text`, `ash_sync`, `approve` and `contract_verify` with the product's options, and the `AcmeGates` check on its declared rung

#### Scenario: a pack may not replace a platform check {#gates/FR-061/S2}
- **GIVEN** an `AcmeGates` check whose id is `readonly`
- **WHEN** the registry is built
- **THEN** it fails naming `AcmeGates` and the platform `readonly` module

#### Scenario: a product ceiling is a bookkeeping kind {#gates/FR-061/S3}
- **GIVEN** an `AcmeGates` check that measures a ceiling and declares its ledger
- **WHEN** the bookkeeping kinds are derived
- **THEN** the ceiling's ledger is listed with its kind, owner and band, and its merge line is in the generated `.gitattributes` block

### Requirement: `gates/FR-062` - a product alias may not shadow a platform task

The `aliases` check SHALL read the product's `mix.exs` aliases and fail,
naming the alias and the task, for each alias whose name is a Mix task
that `gatehouse`, `gatehouse_openspec` or another loaded Lagrange package
defines, or whose name is a task such a package documents as its own
alias (`openspec.check` among them). Under the `:product` preset it SHALL
also fail a `precommit` or `prepush` alias whose body is not exactly
`["gatehouse.run precommit"]` or `["gatehouse.run prepush"]`. The check
SHALL be part of the `:product` preset.

#### Scenario: a shadowing alias fails {#gates/FR-062/S1}
- **GIVEN** a fixture product whose aliases hold `"openspec.check": ["cmd openspec validate --all --strict"]`
- **WHEN** the `aliases` check runs
- **THEN** it fails naming `openspec.check` and the package that owns the name

#### Scenario: a hand-written gate list fails {#gates/FR-062/S2}
- **GIVEN** the `:product` preset and `precommit: ["format --check-formatted", "credo --strict", "test"]`
- **WHEN** the `aliases` check runs
- **THEN** it fails naming `precommit` and the expected body `gatehouse.run precommit`

#### Scenario: the expected aliases pass {#gates/FR-062/S3}
- **GIVEN** `precommit: ["gatehouse.run precommit"]`, `prepush: ["gatehouse.run prepush"]` and a product alias `acme.seed` that no package defines
- **WHEN** the `aliases` check runs
- **THEN** it reports nothing
