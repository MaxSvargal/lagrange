## ADDED Requirements

### Requirement: `testing/FR-1060` - a debt row is reported before its date

The debt check SHALL report, as one finding that does not fail the gate,
each group of debt rows that share a file, an owner and an end date when
that date is today or within `warn_days` days of today. The finding SHALL
name the file, the owner, the date, the number of rows and the days left.
`warn_days` SHALL default to 30 and SHALL be read from the `bookkeeping:`
settings when a project sets it. A `warn_days` of 0 SHALL report no group.
A row past its end date SHALL still fail under `testing/FR-929`.

#### Scenario: rows within the window {#testing/FR-1060/S1}
- **GIVEN** a debt file with 12 rows of owner `@o` ending 20 days from today and 3 rows of owner `@p` ending 25 days from today
- **WHEN** the debt check runs with the default settings
- **THEN** it reports two findings, one naming the file, `@o`, the date, 12 rows and 20 days, the other naming `@p`, 3 rows and 25 days, and the step passes as warned

#### Scenario: rows outside the window {#testing/FR-1060/S2}
- **GIVEN** a debt file whose rows all end 31 days from today
- **WHEN** the debt check runs with the default settings
- **THEN** it reports nothing

#### Scenario: a project's own window {#testing/FR-1060/S3}
- **GIVEN** `bookkeeping: [warn_days: 7]` and a debt row ending 20 days from today
- **WHEN** the debt check runs
- **THEN** it reports nothing for that row

### Requirement: `testing/FR-1061` - an end date that many rows share is reported

The debt check SHALL report, as one finding that does not fail the gate,
each end date that is not yet past on which more than `cliff` debt rows end,
counted across every debt file. The finding SHALL name the date, the
number of rows and each file with its count. `cliff` SHALL default to 200
and SHALL be read from the `bookkeeping:` settings when a project sets it.

#### Scenario: a crowded date {#testing/FR-1061/S1}
- **GIVEN** two debt files with 150 and 90 rows ending on one future date
- **WHEN** the debt check runs with the default settings
- **THEN** it reports one finding naming the date, 240 rows, and each file with its count, and the step passes as warned

#### Scenario: a spread schedule {#testing/FR-1061/S2}
- **GIVEN** two debt files whose rows end on two future dates, 150 on each
- **WHEN** the debt check runs with the default settings
- **THEN** it reports no cliff
