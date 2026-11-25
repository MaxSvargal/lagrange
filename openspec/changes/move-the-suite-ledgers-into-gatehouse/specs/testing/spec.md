## ADDED Requirements

### Requirement: `testing/FR-1199` — a merge that drops a line fails the gate

The gate SHALL report each line a merge resolution dropped: added by one parent since the merge base, not removed by the other, and absent from the result. A line that replaces a base line the other parent also edited SHALL count as the conflict's choice, not a drop. A drop listed in the project's reviewed-drops ledger SHALL pass.

#### Scenario: a dropped line {#testing/FR-1199/S1}
- **GIVEN** a merge whose result lacks a line one parent added to `CHANGELOG.md`
- **WHEN** `merge_check` runs over the merge
- **THEN** it fails naming the file, the line and the parent that added it

#### Scenario: a conflict's own choice {#testing/FR-1199/S2}
- **GIVEN** a merge where both parents edited the same base line and the result keeps one side
- **WHEN** `merge_check` runs
- **THEN** it reports nothing for that line

#### Scenario: a reviewed drop {#testing/FR-1199/S3}
- **GIVEN** the dropped line of S1 listed in the reviewed-drops ledger
- **WHEN** `merge_check` runs
- **THEN** it passes

### Requirement: `testing/FR-1200` — failures known on main are judged against a ledger

The lane judge SHALL pass a lane whose only failing tests are listed in the project's main-failures ledger, SHALL fail a lane with any unlisted failing test, SHALL name each listed test that ran and passed as a row to remove, and SHALL NOT rerun alone a failed test the ledger lists.

#### Scenario: a known failure {#testing/FR-1200/S1}
- **GIVEN** a ledger row for `test/x_test.exs: test y` and a lane where only that test fails
- **WHEN** the lane is judged
- **THEN** the lane passes and the report names the row as known

#### Scenario: a new failure {#testing/FR-1200/S2}
- **GIVEN** the same ledger and a lane where an unlisted test also fails
- **WHEN** the lane is judged
- **THEN** the lane fails naming the unlisted test

#### Scenario: a fixed failure {#testing/FR-1200/S3}
- **GIVEN** the same ledger and a lane where that test ran and passed
- **WHEN** the lane is judged
- **THEN** the lane passes and the report names the row to remove

#### Scenario: a known failure is not rerun alone {#testing/FR-1200/S4}
- **GIVEN** a ledger row for `test/x_test.exs: test y` and a lane where that test and an unlisted test fail
- **WHEN** the lane's failed tests are rerun alone
- **THEN** only the unlisted test is rerun, and the report names the listed one as known

### Requirement: `testing/FR-1201` — golden sets re-record only when volatile fields moved

Golden repair SHALL replace a set with a fresh recording when its items differ from the committed ones only at the paths its manifest lists as volatile. Any other difference SHALL leave the set unchanged and be reported by set, item, field and both values.

#### Scenario: only a volatile field moved {#testing/FR-1201/S1}
- **GIVEN** a set whose manifest lists `created_at` as volatile and a recording that differs only there
- **WHEN** `mix gatehouse.golden.repair` runs
- **THEN** the set's files are the new recording

#### Scenario: a real difference {#testing/FR-1201/S2}
- **GIVEN** a recording that also differs at a field not listed as volatile
- **WHEN** `mix gatehouse.golden.repair` runs
- **THEN** the set is unchanged and the report names the set, item, field and both values

### Requirement: `testing/FR-1202` — a migration changes only its own layer's tables

The migration-layer check SHALL class each migration statement by the project that owns the tables it changes, using the owners the project declares, and SHALL report a migration in one project that changes another project's table, unless the migration is declared historical.

#### Scenario: a product migration alters a framework table {#testing/FR-1202/S1}
- **GIVEN** a product migration that adds a column to a table a framework package owns
- **WHEN** the check runs
- **THEN** it fails naming the migration, the table and its owner

#### Scenario: a historical migration {#testing/FR-1202/S2}
- **GIVEN** the same migration listed as historical
- **WHEN** the check runs
- **THEN** it passes

### Requirement: `testing/FR-1203` — a plaintext value in a secret escrow fails the gate

The gate SHALL fail when a tracked secret escrow file holds a value that is not sops ciphertext, naming the file and key and never printing the value.

#### Scenario: a plaintext value {#testing/FR-1203/S1}
- **GIVEN** a tracked escrow file with one key whose value is plain text
- **WHEN** the `escrow` step runs
- **THEN** it fails naming the file and key, and the output does not hold the value

#### Scenario: an encrypted escrow {#testing/FR-1203/S2}
- **GIVEN** a tracked escrow file whose every value is sops ciphertext
- **WHEN** the `escrow` step runs
- **THEN** it passes
