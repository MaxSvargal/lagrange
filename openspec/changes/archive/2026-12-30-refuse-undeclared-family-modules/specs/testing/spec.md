## ADDED Requirements

### Requirement: `testing/FR-12197` - a new module of a declared family needs a reasoned exit

`Gatehouse.SourceRules.Families` SHALL read a product's families from
`source_rules: [families: [...]]`: a name, a match (a `use`, a behaviour, a
path or a block), an optional line limit, a hint and a ceiling file. A module
that matches a family, whose name no file changed since the base held there,
SHALL be a finding naming the module, the family and the hint, unless it
carries `@moduledoc manual_exit: [family:, reason:]` or `@manual_exit`. An
exit with an empty reason SHALL be a finding. A family with more modules
without an exit than its ceiling SHALL be a finding, and so SHALL a ceiling
above its base value that no person's commit raised.

#### Scenario: a new module without an exit {#testing/FR-12197/S1}
- **GIVEN** the family `small_validation` and a branch that adds a module of it
- **WHEN** `source_rules` runs
- **THEN** the finding names the module, the family and its hint, and a moved or edited module of the base has none

#### Scenario: an exit carries a reason {#testing/FR-12197/S2}
- **GIVEN** two new modules of the family with an exit, one with an empty reason
- **WHEN** `source_rules` runs
- **THEN** only the empty reason is a finding

#### Scenario: a ceiling falls {#testing/FR-12197/S3}
- **GIVEN** a ceiling of 1
- **WHEN** an agent's commit sets it to 2, or a second module joins the family
- **THEN** each is a finding, and a lower ceiling that the count meets is none

### Requirement: `testing/FR-12198` - the lines a branch adds are reported per ticked task

The lane report, the hand-back and a gate run SHALL state the `lib` and
`test` lines a branch adds and removes against its base, the tasks it ticks,
the net `lib` lines per task and the net `test` lines per `lib` line. The
report SHALL refuse nothing. A change moved to the archive SHALL count no
tick.

#### Scenario: two tasks {#testing/FR-12198/S1}
- **GIVEN** a branch with 120 net `lib` lines, 48 `test` lines and two ticked tasks
- **WHEN** the lane report is written
- **THEN** it states 60 `lib` lines per task and 0.4 `test` lines per `lib` line

### Requirement: `testing/FR-12199` - a long module description is a warning in the file a branch touches

The comment budget SHALL warn of a `@moduledoc` over 8 lines in a file the
branch touched, naming the file, and SHALL not name an untouched one. A
description that shows a code example SHALL pass at any length.

#### Scenario: a touched file {#testing/FR-12199/S1}
- **GIVEN** two touched files whose descriptions have 9 lines, one with a code block
- **WHEN** `source_rules` runs
- **THEN** it warns of the one without a code block and fails nothing
