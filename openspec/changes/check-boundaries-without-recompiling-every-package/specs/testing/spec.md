## ADDED Requirements

### Requirement: `testing/FR-1054` - the boundary step reports a violation without a forced recompile

`boundary.packages` SHALL report every Boundary violation of a package
whose build is current, without recompiling the package's unchanged
modules, and SHALL report the same violations as a forced recompile.

#### Scenario: a violation in an unchanged module {#testing/FR-1054/S1}
- **GIVEN** a fixture package compiled once, with a module that calls another boundary's private module
- **WHEN** `boundary.packages` runs with no source changed since that compile
- **THEN** it fails naming the module and the call, and no module of the package is recompiled

#### Scenario: no build yet {#testing/FR-1054/S2}
- **GIVEN** the fixture package of S1 with no `_build`
- **WHEN** `boundary.packages` runs
- **THEN** it compiles the package and fails naming the same module and call
