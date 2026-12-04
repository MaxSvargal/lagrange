## ADDED Requirements

### Requirement: `verification/FR-1427` — a moved test or a deleted duplicate is no weakening

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL read the whole diff, not each path alone. A `test "name"` header removed from one test file and added to another SHALL take its assertions with it: the removed assertion lines of the first that no identical added line of another file paid SHALL be paid by as many added lines of the second, and neither file SHALL then be a weakened or rewritten one. A deleted test file SHALL be accepted when every `@tag subject:` or `@tag scenario:` key it held is held by a test file the tree still has after the diff, and the step SHALL name that file. An assertion removed with no new home, and a deleted test with a key no other file holds, SHALL be refused as before.

#### Scenario: a whole test moved with its assertions reworded {#verification/FR-1427/S1}
- **WHEN** an agent's diff moves a `test` and its four assertion lines to a new file with the assertions reworded, and no `lib/` file changes
- **THEN** the step finds nothing

#### Scenario: a test moved with fewer assertions {#verification/FR-1427/S2}
- **WHEN** an agent's diff moves a `test` to a new file and the new file holds fewer assertion lines than the test lost
- **THEN** the step blocks and names the file and the lines that have no home

#### Scenario: a deleted duplicate whose scenario another file holds {#verification/FR-1427/S3}
- **WHEN** an agent's diff deletes a test file whose `@tag scenario:` key another test file holds
- **THEN** the step finds nothing and names the file that holds the key

#### Scenario: a deleted test whose scenario no file holds {#verification/FR-1427/S4}
- **WHEN** an agent's diff deletes a test file whose `@tag scenario:` key no other test file holds
- **THEN** the step blocks and names the deleted file

### Requirement: `verification/FR-1428` — a test file loads no path of a change that will move

`mix gatehouse.openspec.archive_ready CHANGE` SHALL give a reason for each line of a test or support file outside the change's directory that holds a path under `openspec/changes/CHANGE/` with `__DIR__` or `../` before it, naming the file and the line and saying to move the loaded file to `test/support`. `mix openspec.check` SHALL report each such line whose change is not an open change, archived or missing.

#### Scenario: a test loads a file of the change {#verification/FR-1428/S1}
- **WHEN** `archive_ready` runs on a change whose contract support file a test loads with `Code.require_file(..., __DIR__)`
- **THEN** it refuses and names the test file and line and `test/support`

#### Scenario: a test loads a file of a change that moved {#verification/FR-1428/S2}
- **WHEN** a test file loads a path under `openspec/changes/X/` and no open change X exists
- **THEN** `mix openspec.check` reports the file and line
