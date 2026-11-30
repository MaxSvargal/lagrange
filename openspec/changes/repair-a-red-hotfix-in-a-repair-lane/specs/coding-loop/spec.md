## ADDED Requirements

### Requirement: `coding-loop/FR-1973` - a red hotfix check is split by whether its tests fail alone

The reactor SHALL class each red row of a hotfix check or a hotfix prove
(`coding-loop/FR-1621`) by the tests its report names: `overload` when no
test failed alone and either every failed test passed alone or a failure
names the database's connection limit (`too_many_connections`, or a loop
database that could not be created); `code` otherwise. For `overload` it
SHALL queue the same check of the same tree once more through the
heavy-run queue and start no agent session. A second red row of the same
tree SHALL be `code`. For a `code` row that names at least one test that
failed alone, or a compile step that failed with findings at a file and
line, it SHALL start one repair session (`coding-loop/FR-1974`) keyed by
the hotfix name and the tree, unless that key is open; a `code` row that
names neither SHALL open only the fix-forward item.

#### Scenario: a connection-limit red is checked again with no agent {#coding-loop/FR-1973/S1}
- **GIVEN** a red row of hotfix `realllm` on tree T whose report names no failed test and the failure `FATAL 53300 (too_many_connections)` while creating the loop database
- **WHEN** the reactor acts on it twice
- **THEN** one check of T is queued, no repair session starts, and the second pass queues nothing

#### Scenario: a red whose tests pass alone is overload {#coding-loop/FR-1973/S2}
- **GIVEN** a red row of hotfix `derivemerge` on tree T whose two failed tests both passed alone
- **WHEN** the reactor acts on it
- **THEN** the class is `overload` and one check of T is queued

#### Scenario: a test that fails alone starts one repair session {#coding-loop/FR-1973/S3}
- **GIVEN** a red row of hotfix `derivemerge` on tree T whose report says `fails alone: packages/lagrange_gen/test/lagrange_gen/templates_test.exs:137`, and a second red row of the same tree a minute later
- **WHEN** the reactor acts on both
- **THEN** one repair session runs for `derivemerge` and T with that test as its oracle, and the fix-forward item names the session

#### Scenario: a second red of the same tree is code {#coding-loop/FR-1973/S4}
- **GIVEN** the overload row of S1 and its queued check of T, red again with the same connection-limit failure
- **WHEN** the reactor acts on the second row
- **THEN** the class is `code`, nothing is queued, no repair session starts, and the fix-forward item names both rows

### Requirement: `coding-loop/FR-1974` - a repair session changes code, graded by the tests that failed alone

A repair session SHALL get as its oracle the tests that failed alone and
the compile findings of the red log, with the log and the hotfix branch,
SHALL work on a branch `repair/<name>-<short tree>` cut from the red tree,
and SHALL hand back only when every oracle test passes alone on its tip
and `MIX_ENV=test mix compile --warnings-as-errors` passes in each package
a compile finding named. Its diff against the
red tree SHALL NOT change a test file, except to delete a definition a
compiler warning of that log names unused, nor any file under
`openspec/specs/`, any `contract.yaml`, or a `.golden` file, except golden
files `mix gatehouse.golden.record` wrote for a diff its guard admits
(`testing/FR-1640`). A hand-back that breaks these rules SHALL be refused
naming each path. At most two repair sessions of one hotfix name SHALL end
without a requeue; after the second, only the fix-forward item stays, with
both sessions named.

#### Scenario: a code fix is handed back {#coding-loop/FR-1974/S1}
- **GIVEN** the repair session of `coding-loop/FR-1973/S3`, whose diff changes only `packages/lagrange_gen/priv/templates/subscriptions/domain.ex` and the goldens `mix gatehouse.golden.record` wrote for it
- **WHEN** the session hands back and the oracle test passes alone on its tip
- **THEN** the hand-back is accepted and goes to the mutation step of `coding-loop/FR-1975`

#### Scenario: an edited assertion is refused {#coding-loop/FR-1974/S2}
- **GIVEN** a repair session whose diff changes an `assert` line of its oracle test
- **WHEN** it hands back
- **THEN** the hand-back is refused naming the test path, nothing is queued, and the session counts as ended without a requeue

#### Scenario: an unused helper may be deleted {#coding-loop/FR-1974/S3}
- **GIVEN** a red row whose compile step failed on `warning: function repo/2 is unused` and `warning: function change/1 is unused` in `packages/lagrange_loop/test/lagrange/loop/pinned_inputs_test.exs`, and a repair diff that deletes only those two definitions from that file
- **WHEN** it hands back and the test compile with `--warnings-as-errors` passes in `lagrange_loop`
- **THEN** the hand-back is accepted

### Requirement: `coding-loop/FR-1975` - a repair is queued only when the mutants of its lines die

Before a repair branch is queued, `mix gatehouse.mutate --base <red tree>`
SHALL run over the clauses the repair touched, with the oracle tests and
the tests its diff selects. The branch SHALL be queued only when no mutant
survives; otherwise the surviving mutants SHALL go back to the same
session as its next input, within the bound of `coding-loop/FR-1974`. A
touched clause that no operator mutates SHALL be listed in the hand-back,
not refused.

#### Scenario: a killed repair is queued {#coding-loop/FR-1975/S1}
- **GIVEN** an accepted hand-back whose one touched clause has three mutants, each failing an oracle test
- **WHEN** the mutation step runs
- **THEN** the repair branch is queued as a hotfix with the mutation report beside it

#### Scenario: a surviving mutant is sent back {#coding-loop/FR-1975/S2}
- **GIVEN** an accepted hand-back whose touched clause has a mutant no selected test fails
- **WHEN** the mutation step runs
- **THEN** nothing is queued and the session's next input names the surviving mutant's file, line and operator
