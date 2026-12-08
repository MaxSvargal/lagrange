## ADDED Requirements

### Requirement: `verification/FR-9136` - a debt is named its notice days before its end

The debt check SHALL name, as a finding that does not block, each step
`warns:` window of the configured gates (`verification/FR-1176`) and each
group of debt rows sharing a file, an owner and an end date
(`testing/FR-929`) whose end date is today or within `notice_days` days of
today. The finding SHALL name the item, its end date, its owner and the
days left. `notice_days` SHALL default to 3 and SHALL be read from the
`bookkeeping:` settings when a project sets it. The `bookkeeping.debt`
step's warning SHALL be a standing report (`warns: :report`), so that
`openspec.check` prints it and passes.

#### Scenario: a window and a debt row near their end {#verification/FR-9136/S1}
- **GIVEN** the date 2026-12-04, two debt rows of owner `@bo` ending 2026-12-06, one ending 2027-01-30, and steps whose windows end 2026-12-07, 2026-12-08 and 2026-12-03
- **WHEN** the debt check runs with the default settings
- **THEN** it names two non-blocking findings: the two rows, with 2026-12-06, 2 days and `@bo`, and the window ending 2026-12-07, with 3 days and its change; nothing else

#### Scenario: a project's own notice days {#verification/FR-9136/S2}
- **GIVEN** `bookkeeping: [notice_days: 1]`, a debt row ending 2 days on and a window ending today
- **WHEN** the endings are read
- **THEN** only the window is named, as ending today

### Requirement: `verification/FR-9137` - the train judges an end date one day ahead

A run SHALL judge end dates (a step's `warns:` window and a debt row's
`until:`) at today plus the days `GATEHOUSE_WARNS_AHEAD` names, default 0.
The train's checks SHALL run with `GATEHOUSE_WARNS_AHEAD=1`, so that a
tree whose warning or debt row ends today with open findings is red in the
train on that day, before the date passes on `main`. A person's push SHALL
keep judging at today.

#### Scenario: a run one day ahead {#verification/FR-9137/S1}
- **GIVEN** a warned step whose window ends today and a debt row ending today
- **WHEN** an `openspec.check` run and the debt check judge them at today and at today plus one day
- **THEN** at today the step warns and the row passes; one day ahead the step fails naming the date and the row blocks
