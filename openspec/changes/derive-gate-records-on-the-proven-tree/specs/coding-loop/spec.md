## ADDED Requirements

### Requirement: `coding-loop/FR-389` - the host prepush derives the gate records on the tree it proves

Before its first step, a host prepush SHALL drop every baseline and ceiling
row that no longer holds, and SHALL start no agent turn
(`coding-loop/FR-1968`). It SHALL prove the tree that results and record
the pass with the patch that took SHA to that tree. Importing the pass
SHALL commit the patch alone on SHA, so the new commit's tree is the proved
tree. A patch that touches a path other than a rehearsal record, a baseline
or a ceiling SHALL be refused at import, naming the path.

#### Scenario: the derived rows travel with the pass {#coding-loop/FR-389/S1}
- **GIVEN** a branch at SHA with a baseline row that no longer holds and three open loop changes whose `rehearsal.txt` names an older lib tree
- **WHEN** the host prepush runs for SHA and passes, and then `mix gatehouse.passed.import prepush SHA --patch` runs in the lane
- **THEN** no agent turn ran, the three records are unchanged, the lane holds one new commit touching only the baseline with a `Records-For:` trailer naming SHA, and the imported pass is for that commit

#### Scenario: a stale baseline row is dropped before the steps {#coding-loop/FR-389/S2}
- **GIVEN** a base whose `surface.baseline` lists an export that another package now calls
- **WHEN** the host prepush runs
- **THEN** `package_surface` passes, the records patch drops that one row, and no other row changes

#### Scenario: a patch outside the records is refused {#coding-loop/FR-389/S3}
- **GIVEN** a records patch that also changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`
- **WHEN** the pass is imported
- **THEN** the import exits non-zero naming `runner.ex`, and nothing is committed or imported
