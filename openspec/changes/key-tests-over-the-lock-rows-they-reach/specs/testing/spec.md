## ADDED Requirements

### Requirement: `testing/FR-1095` - a test is keyed over the lock rows it reaches, not the whole lock

The key a pass is recorded under (`testing/FR-003`) SHALL cover, in place of
the `mix.lock` file, a digest of the lock rows of the dependencies the test
reaches (`testing/FR-1096`). A row SHALL count by its name and its text with
the trailing comma removed. The digest SHALL NOT depend on the order of the
rows or on the whitespace between them. A change to a row the test does not
reach SHALL NOT move its key. `mix gatehouse.affected` SHALL select, for a
diff of `mix.lock`, the tests that reach at least one row the diff adds,
removes or changes, and SHALL print that dependency as the cause.

#### Scenario: a row the test does not reach {#testing/FR-1095/S1}
- **GIVEN** a fixture lock with rows `a`, `b` and `c`, and a test whose packages reach `a` and `b`
- **WHEN** the version of `c` changes and the key is computed again
- **THEN** the key is the same

#### Scenario: a row the test reaches {#testing/FR-1095/S2}
- **GIVEN** the fixture of S1
- **WHEN** the version of `b` changes
- **THEN** the key is different

#### Scenario: a dependency of a dependency {#testing/FR-1095/S3}
- **GIVEN** a fixture where the test's package declares `a`, and the lock row of `a` lists `d` among its own dependencies
- **WHEN** the row of `d` changes
- **THEN** the key is different

#### Scenario: row order and whitespace {#testing/FR-1095/S4}
- **GIVEN** the fixture of S1
- **WHEN** the lock is rewritten with its rows in another order and extra blank lines between them
- **THEN** the key is the same

#### Scenario: a diff that names one dependency {#testing/FR-1095/S5}
- **GIVEN** two fixture packages, one reaching `a` and the other reaching only `c`, and a diff that changes only the row of `a`
- **WHEN** `mix gatehouse.affected` selects tests
- **THEN** only the first package's tests are selected, and the printed cause is `mix.lock: a`

### Requirement: `testing/FR-1096` - what a test reaches is a superset of what it can see, and an unreadable declaration reaches the whole lock

The dependencies a test reaches SHALL be every dependency declared in the
`mix.exs` of each package whose files are in the test's closure, of the
test's own package, and of every package they depend on by path, whatever
environment `only:` names, followed through each reached lock row to the
dependencies that row lists. A test that declares `closure: :tree` SHALL
reach the union of every package. A `mix.exs` whose dependency list the scan
cannot read as a literal list, or a reached dependency with no row in the
lock, SHALL widen that test's slice to the whole lock, and `mix gatehouse.affected --explain`
SHALL print the test with the reason. A gate step SHALL compare the scan
with the dependency names `mix deps` reports for each package and SHALL
fail on a difference, naming the package and the dependency.

#### Scenario: a file of another package in the closure {#testing/FR-1096/S1}
- **GIVEN** a test in package `x` whose closure holds a source file of package `y`, and `y` declares `r`
- **WHEN** the reached set is computed
- **THEN** it holds `r` as well as every dependency `x` declares

#### Scenario: a path dependency {#testing/FR-1096/S2}
- **GIVEN** package `x` that depends on package `z` by path, and `z` declares `q`
- **WHEN** the reached set of a test in `x` is computed
- **THEN** it holds `q`

#### Scenario: a dependency list the scan cannot read {#testing/FR-1096/S3}
- **GIVEN** a `mix.exs` whose `deps` function returns the result of a function call
- **WHEN** the key of a test in that package is computed
- **THEN** the slice is the whole lock, and `--explain` prints the test with the cause `mix.exs deps is not a literal list`

#### Scenario: a dependency with no row {#testing/FR-1096/S4}
- **GIVEN** a package that declares `m` and a lock with no row for `m`
- **WHEN** the key is computed, and then the row for `m` is added
- **THEN** the first key is the whole-lock key and names `m` as missing, and the second key differs from the first

#### Scenario: a tree test {#testing/FR-1096/S5}
- **GIVEN** a test tagged `closure: :tree` in a fixture of three packages
- **WHEN** the reached set is computed
- **THEN** it holds the declared dependencies of all three packages

#### Scenario: the scan drifts from Mix {#testing/FR-1096/S6}
- **GIVEN** a fixture package whose scan finds `a` and whose fake `mix deps` output also names `b`
- **WHEN** the gate step runs
- **THEN** it fails naming the package and `b`, and says the scan missed it

### Requirement: `testing/FR-1097` - a global key input says which tests read it, and narrows only with proof

`mix gatehouse.globals` SHALL list every entry of `tests: [globals:]` with the
number of commits in the last 30 days that touched it and the number of
tests its change re-keys. An entry MAY carry a scope in `tests: [scopes:]`,
as either `:reached` (a file under `packages/X/` re-keys the tests that
reach package `X`) or a list of test globs. An entry with no scope SHALL
re-key every test. A scope SHALL need a row in `ops/baselines/globals_scope.tsv`
holding the global, the scope, a fault (a patch to the global that a test
outside the scope could notice), and the number of tests outside the scope
that failed on the faulted tree, which SHALL be zero. A global with a scope
and no row SHALL fail the gate, naming it. The full run of
`block-the-next-landing-on-a-red-full-run` SHALL replay each row and SHALL
fail a row whose faulted tree fails a test outside the scope, naming the
test and the row.

#### Scenario: the list {#testing/FR-1097/S1}
- **GIVEN** a fixture repository with two globals, one touched by three commits in the last 30 days
- **WHEN** `mix gatehouse.globals` runs
- **THEN** each global prints with its commit count and the number of tests it re-keys, which is every test for both

#### Scenario: a migration changes {#testing/FR-1097/S2}
- **GIVEN** a global under `packages/x/priv/repo/migrations/` with scope `:reached`, a test in `x` and a test in `y` that does not reach `x`
- **WHEN** the global changes and `mix gatehouse.affected` selects tests
- **THEN** the test in `x` is selected and the test in `y` is not

#### Scenario: a scope with no proof {#testing/FR-1097/S3}
- **GIVEN** a scope in `.gatehouse.exs` and no row for it in `globals_scope.tsv`
- **WHEN** the gate step runs
- **THEN** it fails naming the global and the missing row

#### Scenario: a scope that is too narrow {#testing/FR-1097/S4}
- **GIVEN** a row whose fault, applied to a scratch tree, makes a test outside the scope fail
- **WHEN** the replay runs
- **THEN** it fails naming the row and that test, and says the scope must widen to include it

#### Scenario: no scope keeps the old rule {#testing/FR-1097/S5}
- **GIVEN** a global with no scope
- **WHEN** it changes
- **THEN** every test is selected, as before this requirement
