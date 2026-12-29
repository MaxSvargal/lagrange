## ADDED Requirements

### Requirement: `verification/FR-9200` - the OpenSpec check judges what a change touches, never history

`mix gatehouse.openspec.check` SHALL report no finding in a file under
`openspec/changes/archive/` unless the diff it judges touches that file or its
change. By default, and with `--base REF`, a finding SHALL block only when the
diff between the working tree and where HEAD left the base (`Gatehouse.Base`)
touches its file or a file of the change that holds it; every other finding
SHALL print as one count per check and SHALL NOT block. An `unlinked` finding
in the diff SHALL block only when the base's copy of its file does not hold
its id. With `--all` the check SHALL sweep the whole tree and fail only when a
check's count of blocking findings rises over its row in
`openspec/check.baseline`, or the file holds no row for a check of
`Gatehouse.OpenSpec.checks/0`; a sweep whose counts fell SHALL rewrite the
file. `--baseline` SHALL write the file from the sweep. Without the file a
sweep SHALL block on every blocking finding. `mix
gatehouse.openspec.tree_check SHA` SHALL count a status finding only in what
SHA changed since it left the base, unless `--all` is given. Lagrange's own
`openspec/check.baseline` SHALL hold a row for every check of the registry.

#### Scenario: an archived change counts only when touched {#verification/FR-9200/S1}
- **GIVEN** an archived change whose contract has a finding
- **WHEN** the check sweeps the tree, or judges a diff that does not touch it
- **THEN** no finding blocks
- **AND** a diff that touches the archived contract blocks on it

#### Scenario: the diff scope {#verification/FR-9200/S2}
- **GIVEN** a stray change directory on the base and a new one in the diff
- **WHEN** the check judges the diff
- **THEN** only the new directory blocks, and the old one prints as one finding outside the diff

#### Scenario: the ratchet {#verification/FR-9200/S3}
- **GIVEN** a baseline written over one finding
- **WHEN** the sweep finds the same one, then a second, then none
- **THEN** the first sweep passes, the second fails naming the baseline, and the third passes and rewrites the row to 0

#### Scenario: a check with no row {#verification/FR-9200/S4}
- **GIVEN** a baseline with no row for one check of the registry
- **WHEN** the check sweeps the tree with `--all`
- **THEN** it fails naming that check

#### Scenario: unlinked is debt {#verification/FR-9200/S5}
- **GIVEN** a spec with an unlinked scenario on the base, and a diff that adds a second unlinked scenario to the same file
- **WHEN** the check judges the diff
- **THEN** only the added scenario blocks

#### Scenario: Lagrange's baseline covers the registry {#verification/FR-9200/S6}
- **GIVEN** the Lagrange tree
- **WHEN** its precommit runs the ops suite's baseline test
- **THEN** every check of `Gatehouse.OpenSpec.checks/0` has a row in `openspec/check.baseline`
