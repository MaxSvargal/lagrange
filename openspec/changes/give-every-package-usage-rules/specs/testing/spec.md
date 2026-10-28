## ADDED Requirements

### Requirement: `testing/FR-294` — every package ships its usage rules

The gate SHALL fail on a framework package that has a `lib/` directory and
no `usage-rules.md`, naming the package. It SHALL also fail on a package
that defines a Spark DSL extension and has no `spark.cheat_sheets` alias,
naming the package and the extension.

#### Scenario: a package without usage rules fails {#testing/FR-294/S1}
- **WHEN** a package has a `lib/` and no `usage-rules.md`
- **THEN** the gate fails naming that package

#### Scenario: a DSL without a cheat sheet fails {#testing/FR-294/S2}
- **WHEN** a package defines a Spark extension and its `mix.exs` has no `spark.cheat_sheets` alias
- **THEN** the gate fails naming the package and the extension
