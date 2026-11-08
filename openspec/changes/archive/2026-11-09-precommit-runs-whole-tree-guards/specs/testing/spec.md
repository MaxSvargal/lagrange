## ADDED Requirements

### Requirement: `testing/FR-1119` - precommit runs the whole-tree guards a diff can break

`mix precommit` SHALL run every `ops/test` file that declares `@moduletag closure: :tree` when the diff touches a source the tree key covers and the file's key holds no recorded pass, SHALL record the pass it gets, and SHALL run none of them otherwise. A whole-tree guard that reads the package trees SHALL declare the tag.

#### Scenario: a package edit selects the guards {#testing/FR-1119/S1}
- **GIVEN** a recorded pass for each `closure: :tree` file in `ops/test`
- **WHEN** a file under `packages/*/lib` changes
- **THEN** the guards named `package_tests_test.exs` and `package_names_its_dependencies_test.exs` have no recorded pass and the step selects them

#### Scenario: an unchanged tree runs none {#testing/FR-1119/S2}
- **GIVEN** every `closure: :tree` file in `ops/test` has a recorded pass under its current key
- **WHEN** `mix precommit` runs
- **THEN** the step selects no file

#### Scenario: the step is scoped to the sources {#testing/FR-1119/S3}
- **GIVEN** a diff touching only `docs/`
- **WHEN** `mix precommit` plans its steps
- **THEN** `tree_guards` is unaffected by the diff, and it is affected by a diff touching `packages/lagrange_engine/lib`
