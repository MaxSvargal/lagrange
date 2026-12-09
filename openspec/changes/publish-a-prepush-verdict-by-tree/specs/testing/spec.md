## ADDED Requirements

### Requirement: `testing/FR-2078` - a prepush verdict is published by tree

`mix gatehouse.run prepush --publish REMOTE` SHALL push the run's verdict,
red or green, to REMOTE as `refs/verdicts/prepush/<tree>`, naming the tree,
the commit, the seat (`GATEHOUSE_SEAT`, else the host name), the gatehouse
version and each step's name, status and whether it passed. A step passes
when it is green and not `skipped`. `Gatehouse.Verdict.lookup/2` SHALL
fetch that ref for a tree and return its verdict, and nil when REMOTE holds
none for that tree.

#### Scenario: a verdict is found after an amend that keeps the tree {#testing/FR-2078/S1}
- **GIVEN** a green verdict published for the tree of HEAD
- **WHEN** HEAD is amended with the same tree and another clone looks up that tree
- **THEN** it reads the verdict with its tree, seat and each step passed

#### Scenario: another tree reads no verdict {#testing/FR-2078/S2}
- **GIVEN** a verdict published for tree T
- **WHEN** a clone looks up tree T2
- **THEN** it reads nil

#### Scenario: a red step is published and named {#testing/FR-2078/S3}
- **GIVEN** a run whose `test` step failed and whose `audit` step was skipped
- **WHEN** its verdict is published and looked up
- **THEN** its status is `failed` and its failed steps are `test` and `audit`

### Requirement: `testing/FR-2079` - a read-only shared pass store joins the selection

Before `Gatehouse.Tests.Affected.select/3` selects, it SHALL copy into the
local store each pass the shared store `GATEHOUSE_SHARED_PASSES` (a
directory or `HOST:PATH`) holds and the local store lacks, by closure key,
and SHALL NOT write the shared store. When the shared store cannot be
listed, the selection SHALL use the local store and print one line saying
so.

#### Scenario: a file passed in the shared store under its key is not selected {#testing/FR-2079/S1}
- **GIVEN** a shared store holding a pass under test A's current key
- **WHEN** a selection runs
- **THEN** A is not selected and the shared store is unchanged

#### Scenario: a shared pass under another key selects the file {#testing/FR-2079/S2}
- **GIVEN** a shared store holding a pass under test A's key, and a change in A's closure since
- **WHEN** a selection runs
- **THEN** A is selected

#### Scenario: an unreachable shared store degrades to the local one {#testing/FR-2079/S3}
- **GIVEN** a shared store path that does not exist
- **WHEN** a selection runs
- **THEN** it prints one `shared passes unreachable` line and selects on the local store

### Requirement: `testing/FR-2080` - a test red twice on unrelated trees is quarantined

A suite run SHALL record each red test file with the tree and whether the
diff from the base reached its closure. When a red file's closure is not
reached and the record holds an unreached red of the same file on another
tree, the run SHALL quarantine the file with the two trees, their messages
and the tracked item `unrelated-red/<file>`, and SHALL take its lane's
verdict from its other files. A reached red SHALL fail whatever the file's
history. `mix gatehouse.quarantine` SHALL list each quarantined file.

#### Scenario: the second unrelated red quarantines the file {#testing/FR-2080/S1}
- **GIVEN** a file red on tree A, whose diff does not reach it
- **WHEN** it is red on tree B, whose diff does not reach it either
- **THEN** it is quarantined with its item and the trees A and B, and is not counted red

#### Scenario: a reached red still fails {#testing/FR-2080/S2}
- **GIVEN** a file with an earlier unrelated red
- **WHEN** it is red on a tree whose diff reaches its closure
- **THEN** it is counted red and not quarantined

#### Scenario: a first unrelated red is not quarantined {#testing/FR-2080/S3}
- **GIVEN** a file with no recorded red
- **WHEN** it is red on a tree whose diff does not reach it
- **THEN** it is counted red and its red is recorded for the next run
