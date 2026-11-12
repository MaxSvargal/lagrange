## ADDED Requirements

### Requirement: `verification/FR-1204` — the record step picks a mutated file's tests from the closure graph, with no coverage run

The mutation record step (`mix mutants.check`, in `gatehouse_openspec`) SHALL select the test files of each mutated file by the same call `mix gatehouse.mutate` makes (`verification/FR-023`): the test files whose closure (`testing/FR-001`) holds that file. It SHALL build the closure graph once per run. It SHALL NOT run `mix test` with `--cover` or any other per-test-file coverage run to choose tests. The cost of the selection SHALL depend on the number of mutated files and the graph, not on the number of test files in the product.

#### Scenario: no coverage process is started {#verification/FR-1204/S1}
- **GIVEN** a fixture product with 40 test files and a diff touching one module that one test file references
- **WHEN** the record step runs
- **THEN** it starts no `mix test --cover` process, and the one test file is the only file run against the mutants

#### Scenario: the step picks what the mutate task picks {#verification/FR-1204/S2}
- **GIVEN** a mutated file with a known closure of three test files
- **WHEN** `mix gatehouse.mutate --dry-run` and the record step select its tests
- **THEN** both name the same three files

#### Scenario: cost does not grow with unrelated tests {#verification/FR-1204/S3}
- **GIVEN** the same diff run against the fixture with 40 test files and with 400 test files, the added 360 referencing nothing mutated
- **WHEN** the record step selects tests
- **THEN** the picked set is the same in both, and the selection starts the same number of OS processes

### Requirement: `verification/FR-1205` — an optional covered run narrows the picked tests and is cached by tree

With `--narrow`, when the picked set for a mutated file exceeds the narrowing count (default 20), the record step SHALL run the picked tests once with coverage, per app, and SHALL keep the test files that executed a line of the mutated file. It SHALL never add a test file the graph did not pick. The result SHALL be cached under the key tree, mutated file and sorted picked set; a second run on the same key SHALL start no coverage process. Without `--narrow`, no covered run SHALL start.

#### Scenario: narrowing drops a test that never runs the module {#verification/FR-1205/S1}
- **GIVEN** 25 picked test files, one of which holds the reference to the mutated module only in a function it never calls
- **WHEN** the step runs with `--narrow`
- **THEN** that file is not run against the mutants, the other 24 are, and exactly one coverage run per app started

#### Scenario: the second run on the same tree uses the cache {#verification/FR-1205/S2}
- **WHEN** the step runs twice with `--narrow` on the same tree
- **THEN** the second run starts no coverage process and picks the same files

#### Scenario: a changed tree misses the cache {#verification/FR-1205/S3}
- **WHEN** a file in the picked set changes between two runs
- **THEN** the second run starts a coverage run

#### Scenario: narrowing is off by default {#verification/FR-1205/S4}
- **WHEN** the step runs without `--narrow` over 25 picked files
- **THEN** no coverage process starts and all 25 are run

### Requirement: `verification/FR-1206` — the record step stops at a ceiling on its wall time

The record step SHALL stop at a ceiling on its wall time, set by `mutation: [ceiling_ms: n]` in `.gatehouse.exs` (default 1,200,000, 20 minutes, until a measurement replaces it). On reaching it, the step SHALL start no new mutant, SHALL stop the running ones, and SHALL list each task with a mutant that did not finish as `unchecked` with the count of mutants not run. Time alone SHALL NOT mark a task checked, and SHALL NOT fail one: an `unchecked` task is reported as a task without a record is. The step's wall time SHALL be recorded as a measurement against the ceiling on the 2026-11-06 diff.

#### Scenario: the ceiling stops the step {#verification/FR-1206/S1}
- **GIVEN** a ceiling of 5 seconds and a fixture whose mutants each take 3 seconds
- **WHEN** the step runs
- **THEN** it exits within the ceiling plus the 10 second stop grace, and the tasks with unfinished mutants are `unchecked`, each with its count

#### Scenario: an unchecked task is not green {#verification/FR-1206/S2}
- **WHEN** the ceiling stopped a task's mutants before one was killed
- **THEN** the step does not report that task's record as verified

#### Scenario: under the ceiling nothing changes {#verification/FR-1206/S3}
- **GIVEN** a fixture whose mutants finish in 2 seconds with a ceiling of 60 seconds
- **WHEN** the step runs
- **THEN** no task is `unchecked`

### Requirement: `verification/FR-1207` — a module the graph cannot place gets a bounded fallback, never a coverage run

A mutated file is unplaced when the closure graph has no node for it. For an unplaced file the step SHALL pick, in order: the test files whose path mirrors the source path (`lib/a/b.ex` to `test/a/b_test.exs`), then the test files whose text names the module. A file picked this way SHALL be run as the picked set and its mutants' rows SHALL say `placed: fallback`. If neither finds a file, its mutants SHALL be `unplaced`, a distinct outcome from `uncovered` (`verification/FR-023/S3`), listed with the survivors (`verification/FR-024`) and not counted as caught. The step SHALL NOT fall back to a coverage run or to the whole suite. If the graph fails to build, every mutated file SHALL be treated as unplaced and the run SHALL say why.

#### Scenario: a mirrored test is found {#verification/FR-1207/S1}
- **GIVEN** a mutated file outside the graph's sources with a test at the mirrored path
- **WHEN** the step runs
- **THEN** that test is run, and the mutant's row says `placed: fallback`

#### Scenario: a test naming the module is found {#verification/FR-1207/S2}
- **GIVEN** an unplaced file with no mirrored test and one test file naming its module
- **WHEN** the step runs
- **THEN** that file is run

#### Scenario: nothing is found {#verification/FR-1207/S3}
- **GIVEN** an unplaced file and no test naming it
- **WHEN** the step runs
- **THEN** its mutants are `unplaced`, none is run, none is counted as caught, and no coverage process starts

#### Scenario: the graph fails to build {#verification/FR-1207/S4}
- **GIVEN** a tree whose graph build raises
- **WHEN** the step runs
- **THEN** every mutated file is treated as unplaced, the failure is printed, and the step does not run the full suite
