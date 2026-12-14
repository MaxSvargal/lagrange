## ADDED Requirements

### Requirement: `coding-loop/FR-2240` - the health pass alerts on a debt near its end and opens a task to pay it

The health pass SHALL read the endings of its checkout
(`verification/FR-9153`) and keep each as one `alert` item keyed
`ending:KEY` (`coding-loop/FR-1617`), whose reason names the item, its end
date, its owner and the days left. For each ending no direction yet names,
it SHALL open one direction to the orchestrator (`coding-loop/FR-2053`)
whose source is the alert's key and whose done criterion is the item paid
or its date moved. An ending outside its notice days, or paid, SHALL resolve
its alert and open no direction.

#### Scenario: an ending is an alert and one direction {#coding-loop/FR-2240/S1}
- **GIVEN** the date 2026-12-04, a debt row of owner `@bo` ending 2026-12-06 and a step window ending 2026-12-07 owned by `pay-it`
- **WHEN** the health pass runs twice
- **THEN** two `ending:` alerts name the row with 2026-12-06 and `@bo` and the window with 2026-12-07 and `pay-it`, and two directions are open, one per alert, after both passes

#### Scenario: a paid ending resolves {#coding-loop/FR-2240/S2}
- **GIVEN** the alerts of S1
- **WHEN** the row is paid, the window moves to 2026-12-08, and the health pass runs again
- **THEN** both alerts are resolved and no direction is added
