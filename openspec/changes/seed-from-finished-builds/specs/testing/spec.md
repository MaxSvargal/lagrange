## ADDED Requirements

### Requirement: `testing/FR-934` — a seeded build is finished and whole

The lane runner SHALL seed a package's test build only from a dependency build that holds its `ebin/<dep>.app`. A copy SHALL land whole or not at all. A copy that fails SHALL NOT fail the step, and SHALL leave the package to compile that dependency.

#### Scenario: a build another step is still compiling {#testing/FR-934/S1}
- **WHEN** the only source for a dependency has `ebin` but no `.app` yet
- **THEN** seeding leaves the package without that dependency's build

#### Scenario: a copy that fails {#testing/FR-934/S2}
- **WHEN** a file of the source cannot be read during the copy
- **THEN** seeding returns, and the package's build holds neither the dependency nor a partial copy
