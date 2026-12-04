## ADDED Requirements

### Requirement: `gates/FR-1581` - each package stays within its module and line budget

The gate SHALL fail a package whose `defmodule` count or `lib` line
count is over its `modules` or `lib_lines` row in `complexity.ceiling`,
naming the package, the measure and the row. The writer SHALL record a
row at the measure plus the approved band, and SHALL lower it as the
package shrinks. A row raised past the band SHALL carry a reason, and
SHALL fail without one.

#### Scenario: a package over its budget fails {#gates/FR-1581/S1}
- **GIVEN** a package with a `modules 10` row and 11 modules
- **WHEN** the gate runs
- **THEN** it fails naming the package, `11` and `10`

#### Scenario: a package at its budget passes {#gates/FR-1581/S2}
- **WHEN** the package holds exactly 10 modules and 900 lines against `lib_lines 1000`
- **THEN** the gate passes

#### Scenario: a raise without a reason fails {#gates/FR-1581/S3}
- **GIVEN** the row on `main` is `modules 10`
- **WHEN** a diff writes `modules 14` with no reason
- **THEN** the gate fails naming the row, and `modules 14 the adapters moved in` passes
