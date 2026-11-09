## ADDED Requirements

### Requirement: `verification/FR-1123` - every warning the base carries has a row naming its owner change and its expiry

The register SHALL be `ops/baselines/warnings.tsv`, or the path of
`gates: [warnings:]`. Each row SHALL hold the step name, the warning's
key and a comment `# owner: <change> until: <YYYY-MM-DD>`, the form of
the debt rows of `testing/FR-929`. A warning's key SHALL be the first
path or row key its line names, else the line with each run of digits
replaced by `N`. A row SHALL match a warning of the same step and key.
The `warnings` gate step SHALL report, naming the row and the fix: a
row whose owner names no open change on the tree; a row with no
`until:`; and a row the diff adds, or whose `until:` the diff moves
later, with an `until:` more than 60 days after the run's date. `mix
gatehouse.warnings` SHALL print every warning of a full run on the tree
with its matching row, or `unregistered`.

#### Scenario: a registered warning {#verification/FR-1123/S1}
- **GIVEN** a register row `spec bytes	openspec/specs/testing/spec.md	# owner: split-the-gates-out-of-the-testing-capability until: 2026-12-31` and an open change of that name
- **WHEN** `mix gatehouse.warnings` runs on a tree whose spec is over its row
- **THEN** the `spec bytes` warning is printed with that row

#### Scenario: a count that moves keeps its key {#verification/FR-1123/S2}
- **GIVEN** a `complexity` warning line naming no path, `12 modules over 400 lines against 9`, and a row keyed `N modules over N lines against N`
- **WHEN** the warning's numbers become 13 and 9
- **THEN** the row still matches it

#### Scenario: an owner that is not open {#verification/FR-1123/S3}
- **GIVEN** a row whose owner is a change in the archive index
- **WHEN** the `warnings` step runs
- **THEN** it reports the row, naming the owner as archived and the fix `name an open change, or pay the warning`

#### Scenario: an expiry too far out {#verification/FR-1123/S4}
- **GIVEN** a run dated 2026-11-06 and a diff that adds a row with `until: 2027-02-01`
- **WHEN** the `warnings` step runs
- **THEN** it reports the row, naming 2027-01-05 as the latest date allowed

### Requirement: `verification/FR-1124` - a landing refuses a tree that adds a warning

The landing's full run on the merged tree (`coding-loop/FR-032` and the
landing queue) SHALL compare the tree's warnings with the register of
that tree, and SHALL return the entry, landing nothing, when a warning
matches no row, naming each such warning's step and key and the fix
`pay it, or add a register row with an open owner change and an expiry`.
A warning that matches a row SHALL NOT stop the landing. The hand-back's
trial merge SHALL report the same warnings as findings in its verdict.

#### Scenario: a new warning is refused {#verification/FR-1124/S1}
- **GIVEN** a base whose full run warns once, with a matching row, and a lane whose merge grows `docs/agents/gates.md` over its row with no row for it
- **WHEN** the lander runs the lane's entry
- **THEN** the base's head is unchanged, the entry is returned naming `docs.rules` and `docs/agents/gates.md`, and the fix line is printed

#### Scenario: a known warning passes {#verification/FR-1124/S2}
- **GIVEN** the same base and a lane whose merge adds no warning
- **WHEN** the lander runs the lane's entry
- **THEN** the lane lands, and the landing's summary counts one known warning

#### Scenario: a lane that registers its warning {#verification/FR-1124/S3}
- **GIVEN** the lane of S1 with a register row for the new warning owned by the lane's open change and expiring within 60 days
- **WHEN** the lander runs the lane's entry
- **THEN** the lane lands

#### Scenario: the trial merge says it first {#verification/FR-1124/S4}
- **GIVEN** the lane of S1
- **WHEN** `mix gatehouse.handback` runs in it
- **THEN** its verdict is `failed` with a finding naming the unregistered warning

### Requirement: `verification/FR-1125` - an expired, orphaned or idle row is an error

The `warnings` step SHALL fail, naming the row, its owner and its date,
when the run's date is after a row's `until:`. It SHALL fail when the
run is a full run on the base and a row matches no warning, naming the
row as paid, and `mix fix` SHALL delete such rows. The person queue
(`verification/FR-1068`) SHALL read the register as a debt file, so rows
ending within its window form a `deadline` item.

#### Scenario: an expired row {#verification/FR-1125/S1}
- **GIVEN** a row with `until: 2026-11-05` matching a warning the tree still prints
- **WHEN** the `warnings` step runs on 2026-11-06
- **THEN** the step fails naming the row, its owner and 2026-11-05

#### Scenario: a paid warning leaves its row {#verification/FR-1125/S2}
- **GIVEN** a row whose warning a full run on the base no longer prints
- **WHEN** the `warnings` step runs, then `mix fix`, then the step again
- **THEN** the first run fails naming the row as paid, `mix fix` deletes the row, and the second run passes

#### Scenario: a row near its date is a person item {#verification/FR-1125/S3}
- **GIVEN** two rows ending within 30 days, owned by two changes
- **WHEN** `mix gatehouse.needs_person` runs
- **THEN** it lists one `deadline` item anchored at the register naming both owners and the first date as due

### Requirement: `verification/FR-1126` - a gate run prints a known warning as a count and a new one in full

A gate run SHALL print the warnings that match register rows as one
line, `known warnings: <count> (<register path>), next expiry <date>
(<owner>)`, and SHALL NOT print their text, and SHALL print each warning
that matches no row in full. A step whose only warnings match rows SHALL
end `ok` in the run's table, with the count of known warnings beside it.
`--verbose` SHALL print the known warnings in full.

#### Scenario: only known warnings {#verification/FR-1126/S1}
- **GIVEN** a tree whose `spec bytes` and `docs.rules` warnings each match a row
- **WHEN** `mix prepush` runs
- **THEN** both steps end `ok` with a known count, the output holds the one `known warnings: 2` line, and neither warning's text is printed

#### Scenario: a new warning stands alone {#verification/FR-1126/S2}
- **GIVEN** the tree of S1 and a diff that adds a `prompt_names` warning with no row
- **WHEN** `mix precommit` runs
- **THEN** `prompt_names` ends `warned` with its text printed, and the known warnings are one line
