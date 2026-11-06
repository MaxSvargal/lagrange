## ADDED Requirements

Reason (`testing/FR-931`): nothing relates a product's code size to what it
declares, and one product has 1,274 code lines per resource.

### Requirement: `testing/FR-1015` — code per declaration only falls

When `complexity: [declarations:]` is set, the complexity step SHALL
measure, per package, its `lib` lines and its `test` lines, each divided by
its declaration count and rounded down. It SHALL report each measure that
is above its row in `complexity.ceiling`, and SHALL NOT block. Writing the
ceiling SHALL only lower these rows.

#### Scenario: code grows faster than declarations {#testing/FR-1015/S1}
- **WHEN** a commit adds 500 `lib` lines and no declaration, and the measure passes its row
- **THEN** the step ends `warned` and reports `lines_per_declaration` with both values

#### Scenario: writing never raises {#testing/FR-1015/S2}
- **WHEN** `--write` runs while `test_lines_per_declaration` is above its row
- **THEN** the row keeps its value

### Requirement: `testing/FR-1016` — a declaration is a module that uses a declared DSL

A declaration SHALL be a module under the package's `lib` that `use`s a
module named in `declarations:`, read from source. A module SHALL count
once however many such `use` lines it holds. With no declaration, the step
SHALL write neither row.

#### Scenario: a test support resource does not count {#testing/FR-1016/S1}
- **WHEN** a module under `test/support` uses `Ash.Resource`
- **THEN** the declaration count is unchanged

#### Scenario: no declarations {#testing/FR-1016/S2}
- **WHEN** `declarations:` is set and the package has no module that uses a named module
- **THEN** `complexity.ceiling` gains neither row and nothing is reported
