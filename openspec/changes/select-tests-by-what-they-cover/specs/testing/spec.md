## ADDED Requirements

### Requirement: `testing/FR-1381` - a coverage run records what each test file executed

A test run with coverage recording on SHALL record, for each test file, the
repository modules whose code ran while one of that file's test modules ran,
and, for each app, the repository modules whose code ran while none of its
test modules ran or that were loaded before recording started; a module
whose code ran while several test modules ran SHALL be recorded for each of
them. The merged map SHALL also hold each repository code file's direct
compile-time dependencies, the modules each code file defines, the commit
the run checked out and a format version, and SHALL be stored as one
commit under the ref `refs/gatehouse/coverage` whose message names that
commit, replacing the map the ref held.

#### Scenario: a module counts for the test module that ran it {#testing/FR-1381/S1}
- **GIVEN** test file A runs module X, test file B runs module Y, and the two run one after the other
- **WHEN** the run's recording is merged
- **THEN** the map records X for A and Y for B, and neither for the other

#### Scenario: concurrent test modules share what ran {#testing/FR-1381/S2}
- **GIVEN** test files A and B run at the same time and only A's tests run module X
- **WHEN** the run's recording is merged
- **THEN** the map records X for both A and B

#### Scenario: code run outside every test module counts for the app {#testing/FR-1381/S3}
- **GIVEN** the app's test helper runs module H before any test module starts
- **WHEN** the run's recording is merged
- **THEN** the map records H in the app's load set and in no test file's set

#### Scenario: the ref holds one map, keyed by its commit {#testing/FR-1381/S4}
- **GIVEN** a map published for commit C1 and then one for commit C2
- **WHEN** the ref is read
- **THEN** it returns the map of C2 with C2 as its commit, and the ref's commit message names C2

### Requirement: `testing/FR-1382` - the affected run selects by what the tests executed

`mix gatehouse.affected --since-base --by coverage` SHALL select, from the
diff between the fork (`testing/FR-1374`) and the working tree, every test
file whose recorded modules or whose app's load set hold a recompiled
module: a module defined by a changed or removed code file, or by a code
file that depends at compile time, directly or through other files, on one;
and every test file whose own source names a recompiled module. A test
file the map holds no set for, whose file changed since the map's commit,
or whose recorded modules or app load set hold a module recompiled between
the map's commit and the fork, and every changed file that is not
compiled code, SHALL be decided by the selection of `testing/FR-1374`.
`--explain` SHALL name, for each selected test, the recompiled module or the
cause the static selection gave.

#### Scenario: a test that never ran the changed module is not selected {#testing/FR-1382/S1}
- **GIVEN** a map in which test A executed module B and test C executed module C only, and a branch that changes the file of B
- **WHEN** `mix gatehouse.affected --since-base --by coverage --explain --dry-run` runs
- **THEN** A is selected with the cause naming `Shop.Hosting.B`, and C is not selected

#### Scenario: a compile-time dependent recompiles {#testing/FR-1382/S2}
- **GIVEN** a map in which file F depends at compile time on the file of module M, test T executed only F's module, and a branch that changes M's file
- **WHEN** the selection runs
- **THEN** T is selected with the cause naming F's module

#### Scenario: the load set selects every test of its app {#testing/FR-1382/S3}
- **GIVEN** a map whose app load set holds module H and a branch that changes H's file
- **WHEN** the selection runs
- **THEN** every test file of that app is selected

#### Scenario: what the map cannot see goes to the static selection {#testing/FR-1382/S4}
- **GIVEN** a map, a branch that adds a test file and changes a data file one test reads, and a test whose recorded module changed between the map's commit and the fork
- **WHEN** the selection runs
- **THEN** each of the three is selected exactly when the selection of `testing/FR-1374` selects it, with that selection's cause

#### Scenario: a test that names a changed module is selected {#testing/FR-1382/S5}
- **GIVEN** a map in which test S recorded no module of file L, S's source names L's module, and a branch that changes L
- **WHEN** the selection runs
- **THEN** S is selected

### Requirement: `testing/FR-1383` - without a usable map the coverage selection runs every test

When the ref holds no map, the map cannot be read, its format version is not
the reader's, its commit is not an ancestor of the fork, or more than the
`tests: [coverage: [max_behind:]]` setting (default 200) commits separate
its commit from the fork, `mix gatehouse.affected --since-base --by coverage`
SHALL print one line `coverage: <reason>` and select every test file with
the cause `no coverage map`. With no fork, the selection of
`testing/FR-1375` SHALL apply. A `--by` value other than `coverage`, or
`--by` without `--since-base`, SHALL stop with a usage error and run
nothing.

#### Scenario: a missing map runs the whole suite {#testing/FR-1383/S1}
- **GIVEN** a checkout with no `refs/gatehouse/coverage`
- **WHEN** `mix gatehouse.affected --since-base --by coverage --dry-run` runs
- **THEN** it prints `coverage: no map at refs/gatehouse/coverage` and selects every test file

#### Scenario: a map off the branch's history runs the whole suite {#testing/FR-1383/S2}
- **GIVEN** a map whose commit is on another branch, not an ancestor of the fork
- **WHEN** the selection runs
- **THEN** it prints a `coverage:` line naming the map's commit and selects every test file

#### Scenario: a map too far behind runs the whole suite {#testing/FR-1383/S3}
- **GIVEN** `max_behind: 1` and a map two commits behind the fork
- **WHEN** the selection runs
- **THEN** it prints a `coverage:` line naming the 2 commits and selects every test file

#### Scenario: an unknown selector is a usage error {#testing/FR-1383/S4}
- **WHEN** the task runs with `--by reach`, or with `--by coverage` and no `--since-base`
- **THEN** it stops naming `--by` before the graph is read

### Requirement: `testing/FR-1384` - a full run counts what the coverage selection missed

A full run of the suite with the recorder on SHALL, when the coverage map is
usable for HEAD under `testing/FR-1383`, compute the coverage selection from
the map's commit to the tree it ran, print one line
`coverage miss: <file>` for each failing test file that selection does not
hold, and append one row with the date, the tree, the map's commit, the
count of failing files and the missed files to the ledger
`coverage-misses.tsv` beside the pass store. `mix gatehouse.coverage.misses`
SHALL print the rows' total failing files, total missed files and their
ratio.

#### Scenario: a failure the selection missed is named {#testing/FR-1384/S1}
- **GIVEN** a usable map that records test A executing only module B, a tree that changed module C since the map's commit, and a full run in which A fails
- **WHEN** the run's misses are counted
- **THEN** it prints `coverage miss: <A>` and the ledger row names A with 1 failing file

#### Scenario: the rate reads the ledger {#testing/FR-1384/S2}
- **GIVEN** a ledger of two rows with 3 and 1 failing files and one missed file in total
- **WHEN** `mix gatehouse.coverage.misses` runs
- **THEN** it prints 4 failing files, 1 missed and the rate 0.25
