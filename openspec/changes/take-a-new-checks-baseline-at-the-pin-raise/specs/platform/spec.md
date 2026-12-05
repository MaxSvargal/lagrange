## ADDED Requirements

### Requirement: `platform/FR-347` - a pin raise takes the baseline of each check new since the old pin

When `mix lagrange.upgrade` moves the product's pin past the commit that
adds a check declaring a baseline, it SHALL write that check's current
findings into the check's row file as rows carrying an owner, an end
date, a follow-up and the new pin, before its precommit runs, and SHALL
print each row and name the file in the commit message it writes. A check
the old pin already holds SHALL be left unchanged.

#### Scenario: a new check's findings become rows {#platform/FR-347/S1}
- **GIVEN** a fixture product with two copies of platform modules, pinned at a ref without the copies check
- **WHEN** `mix lagrange.upgrade` moves the pin to a ref with the copies check
- **THEN** `copies.exemptions` holds two rows naming the new ref, each with an owner, an end date and a follow-up, the message names the file, and the run's precommit passes

#### Scenario: a check the old pin holds is left alone {#platform/FR-347/S2}
- **GIVEN** the same product pinned at a ref that already has the copies check and no rows
- **WHEN** `mix lagrange.upgrade` moves the pin to a later ref
- **THEN** no row is written and the copies step of its precommit fails on the two copies

#### Scenario: the dry run plans the rows {#platform/FR-347/S3}
- **WHEN** the upgrade of S1 runs with `--dry-run`
- **THEN** it prints the baseline step as planned with two rows and writes nothing

### Requirement: `platform/FR-348` - a check accepts the rows a pin raise adds for a check new since the base's pin

A check declaring a baseline SHALL accept a row its base does not hold
only when the tree's Lagrange pin differs from the base's, the row names
the tree's pin, and the check did not exist at the base's pin; every
other row the base does not hold SHALL fail as `platform/FR-264/S5` says.

#### Scenario: the raise's rows pass {#platform/FR-348/S1}
- **GIVEN** a branch whose only commit raises the pin past the copies check and adds rows naming the new pin
- **WHEN** the copies check runs against the base
- **THEN** it reports no finding for those rows

#### Scenario: a later branch cannot add a row {#platform/FR-348/S2}
- **GIVEN** a base that holds the raise of S1, and a branch that adds a copy and a row naming the same pin
- **WHEN** the copies check runs
- **THEN** the row fails with "the base does not hold this row"

#### Scenario: a row for a check the old pin had fails {#platform/FR-348/S3}
- **GIVEN** a branch that raises the pin from a ref that already has the copies check and adds a row naming the new pin
- **WHEN** the copies check runs
- **THEN** the row fails with "the base does not hold this row"
