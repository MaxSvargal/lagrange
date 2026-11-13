## ADDED Requirements

### Requirement: `coding-loop/FR-389` - the host prepush derives the gate records on the tree it proves

Before its first step, a host prepush SHALL rehearse in one turn every open
change whose rehearsal record names another tree of
`packages/lagrange_loop/lib` than its worktree, and SHALL drop every
baseline and ceiling row that no longer holds. It SHALL prove the tree
that results and record the pass with the patch that took SHA to that
tree. Importing the pass SHALL commit the patch alone on SHA, so the new
commit's tree is the proved tree. A patch that touches a path other than a
rehearsal record, a baseline or a ceiling SHALL be refused at import,
naming the path.

#### Scenario: a stale record is rehearsed and travels with the pass {#coding-loop/FR-389/S1}
- **GIVEN** a branch at SHA whose base landed a change to `runner.ex`, three open loop changes whose `rehearsal.txt` names the older lib tree, and a stub agent CLI that converges
- **WHEN** the host prepush runs for SHA and passes, and then `mix gatehouse.passed.import prepush SHA --patch` runs in the lane
- **THEN** one rehearsal turn ran, the three records name the proved lib tree, the lane holds one new commit touching only those three files with a `Records-For:` trailer naming SHA, and the imported pass is for that commit

#### Scenario: a stale baseline row is dropped before the steps {#coding-loop/FR-389/S2}
- **GIVEN** a base whose `surface.baseline` lists an export that another package now calls
- **WHEN** the host prepush runs
- **THEN** `package_surface` passes, the records patch drops that one row, and no other row changes

#### Scenario: a patch outside the records is refused {#coding-loop/FR-389/S3}
- **GIVEN** a records patch that also changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`
- **WHEN** the pass is imported
- **THEN** the import exits non-zero naming `runner.ex`, and nothing is committed or imported

### Requirement: `coding-loop/FR-390` - the rehearsal step fails a lane only for its own changes

In every gate, the `loop.rehearsal` step SHALL fail only a change whose
directory the diff touches or that a `Change:` trailer of the range names,
and only when the diff changes the loop's accounting files. A missing or
stale record of any other open change SHALL be a base note naming the
change and `mix lagrange.loop rehearse --stale`, and SHALL NOT fail the
step.

#### Scenario: another change's stale record is a note {#coding-loop/FR-390/S1}
- **GIVEN** a branch of change `c` that changes `runner.ex` with a current record, and 12 other open changes whose records name the base's lib tree
- **WHEN** `mix prepush` runs without a derive phase
- **THEN** `loop.rehearsal` passes and prints one base note naming the 12 changes and `mix lagrange.loop rehearse --stale`

#### Scenario: the lane's own stale record still fails {#coding-loop/FR-390/S2}
- **GIVEN** the same branch with `c`'s record naming the base's lib tree
- **WHEN** `mix prepush` runs
- **THEN** `loop.rehearsal` fails naming `c` and `mix lagrange.loop rehearse c`, and not the 12 others

#### Scenario: a base with only stale records is not red {#coding-loop/FR-390/S3}
- **GIVEN** a base head whose only gate finding would be stale records of open changes
- **WHEN** the loop's start check runs the finish gate on the base head
- **THEN** the gate passes with a base note and the loop starts
