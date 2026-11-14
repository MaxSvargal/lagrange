## ADDED Requirements

### Requirement: `verification/FR-1278` - a declared mechanism key implies its members

When `openspec: [ash_verify: [mechanisms:]]` names a mechanism table,
the contract grader SHALL grade, on each resource that declares a key
and value a table row matches, every member of that row as a claim the
contract declared, unless the contract states that member itself or
lists it under `removed:`; the contract's own statement SHALL then be
graded in its place. A row's `when:` condition SHALL be read on the
resource's declared claims and DSL facts, never on derived members. A
derived member SHALL keep the criterion id a declared one has, SHALL be
reported with the key it came from, and SHALL never be scope creep. A
resource marked `operation: removed` SHALL derive nothing. With no
`mechanisms:` setting the grader SHALL grade as before.

#### Scenario: an implied member not yet built is remaining work {#verification/FR-1278/S1}
- **GIVEN** a table row `archival: true` implying actions `archive` (destroy), `archived` (read) and `unarchive` (update), and a fixture resource with `archive` and `archived` only
- **WHEN** a contract declaring that resource with `archival: true` and no actions is graded
- **THEN** the grader exits 1, names `resource:<M>/action:unarchive` as remaining work derived from `archival`, and names neither `archive` nor `archived`

#### Scenario: implied members that are built are not creep {#verification/FR-1278/S2}
- **GIVEN** the row of S1 and a fixture resource with all three actions
- **WHEN** the same contract is graded
- **THEN** the grader exits 0 and `scope_creep` is empty

#### Scenario: a condition the resource does not meet derives nothing {#verification/FR-1278/S3}
- **GIVEN** a row `paper_trail: true` implying `restore_version` under `when: {action_type: update}`, and a fixture resource with no update action in its contract or its DSL
- **WHEN** a contract declaring `paper_trail: true` is graded
- **THEN** no claim on `restore_version` is graded or reported

#### Scenario: the contract's own statement overrides the row {#verification/FR-1278/S4}
- **GIVEN** the row of S1, and a contract that declares `archive` with type `update` on a fixture resource whose `archive` is a destroy action
- **WHEN** the contract is graded
- **THEN** the grader exits 1 on the type of `resource:<M>/action:archive` as the contract states it, and grades `archive` once

#### Scenario: a declared removal is not derived {#verification/FR-1278/S5}
- **GIVEN** the row of S1, and a contract with `archival: true` and `removed: [action:unarchive]` on a fixture resource without `unarchive`
- **WHEN** the contract is graded
- **THEN** the grader grades `unarchive` as absent and does not report it as remaining work

### Requirement: `verification/FR-1279` - the mechanism table is checked and restatement is reported

The grader SHALL check the mechanism table before grading any contract
and SHALL exit 3, naming the file and the row, when the file is
missing or unparsable, a row lacks `key`, `value` or `members`, a
member is not an attribute, action, relationship or identity entry, a
member uses a key the contract vocabulary does not grade, or a `when:`
condition is neither `action_type` nor `key`. A key a row names SHALL
be graded vocabulary at the resource level. A contract entry equal to
the member a matching row implies SHALL be listed under `restated` and
SHALL NOT change the exit code. When no `readonly:` glob covers the
table's path, the grader SHALL print a note naming the path.

#### Scenario: a malformed row cannot grade {#verification/FR-1279/S1}
- **WHEN** a table row names a member `{policy: {minimum: 1}}` and any contract is graded
- **THEN** the grader exits 3 and names the table's path and the row's index

#### Scenario: a table key is not an ungraded key {#verification/FR-1279/S2}
- **GIVEN** a row for `contact_info: true` and no product key setting for `contact_info`
- **WHEN** a contract declaring `contact_info: true` on a resource whose DSL holds the implied attribute is graded
- **THEN** the grader exits 0 and `ungraded_keys` is empty

#### Scenario: a restated member is a note {#verification/FR-1279/S3}
- **GIVEN** the row of `verification/FR-1278/S1` and a fixture resource with all three actions
- **WHEN** a contract that declares `archival: true` and lists `{name: archive, type: destroy}` is graded
- **THEN** the grader exits 0 and `restated` names `resource:<M>/action:archive` with key `archival`

#### Scenario: an unprotected table is named {#verification/FR-1279/S4}
- **WHEN** the table is `openspec/mechanisms.yaml` and no `readonly:` glob of `.gatehouse.exs` matches it
- **THEN** the grader's output carries a note naming `openspec/mechanisms.yaml`, and the exit code is the one grading gives
