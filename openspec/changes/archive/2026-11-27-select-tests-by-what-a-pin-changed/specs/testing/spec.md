## ADDED Requirements

### Requirement: `testing/FR-1494` - a lock change selects by the dependencies it changed

`mix.lock` SHALL NOT be a global of the affected run. When `mix.lock` changed
between the base and the working tree, the affected run SHALL compare the two
locks and, for each entry that changed, SHALL select the test files whose
closure references a module of that dependency. For a git or path dependency
whose old and new revisions are both readable, it SHALL select only the test
files whose closure references a module defined in a file that differs
between the two revisions. For a Hex entry, or a revision it cannot read, it
SHALL select every test file of each app that depends on that dependency.
With `--explain`, each such file SHALL name the dependency and, when known,
the changed file of that dependency that selected it.

#### Scenario: a pin bump selects what loads the changed modules {#testing/FR-1494/S1}
- **GIVEN** a product whose only change is the `mix.lock` revision of a git dependency, where one file of the dependency changed between the two revisions, and two test files of which one references a module defined in that file
- **WHEN** `mix test.affected --since BASE` runs
- **THEN** the first test file is selected and the second is not, and `--explain` names the dependency and its changed file

#### Scenario: an unreadable revision selects the apps that depend on it {#testing/FR-1494/S2}
- **GIVEN** the same change where the old revision of the dependency cannot be read, or a Hex entry changed
- **WHEN** `mix test.affected --since BASE` runs
- **THEN** every test file of each app that depends on that dependency is selected, and no test file of an app that does not
