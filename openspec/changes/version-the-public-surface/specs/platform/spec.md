## ADDED Requirements

### Requirement: `platform/FR-099` — events and tasks are part of the surface

A package's snapshot SHALL hold its telemetry events and its product-facing mix tasks. Removing one SHALL need the same breaking entry as removing a function.

#### Scenario: a removed event {#platform/FR-099/S1}
- **WHEN** a package stops declaring an event and its changelog has no breaking entry
- **THEN** the gate fails and names the event

#### Scenario: a renamed task {#platform/FR-099/S2}
- **WHEN** a product-facing task's name changes without a breaking entry
- **THEN** the gate fails and names the task

### Requirement: `platform/FR-100` — an upgrade shows its impact before it runs

`mix lagrange.upgrade` with a dry-run option SHALL list each row the target commit drops that this product names, with the files naming it and whether an upgrader covers it. It SHALL change no file.

#### Scenario: a dropped function {#platform/FR-100/S1}
- **WHEN** the target drops a function the product calls in two files, with no upgrader
- **THEN** the output names the function and the two files, says no upgrader covers it, and no file changed

### Requirement: `platform/FR-101` — a published row leaves with notice

A published row SHALL leave only when an upgrader rewrites its callers or when it has carried a deprecation for at least 30 days.

#### Scenario: an abrupt removal {#platform/FR-101/S1}
- **WHEN** a row is removed with no upgrader and no 30-day-old deprecation
- **THEN** the gate fails and names the row

#### Scenario: an upgrader covers it {#platform/FR-101/S2}
- **WHEN** a row is removed and an upgrader names it
- **THEN** the gate passes

### Requirement: `platform/FR-156` - a package-wide breaking entry covers only the rows its own commit dropped

A `<package>/*` entry under `### Breaking` SHALL name only the rows that
the commit adding the entry dropped from that package's snapshot. A row
dropped by any later commit in the same version SHALL need its own
breaking entry, and the check SHALL name it.

#### Scenario: a later drop under the wildcard {#platform/FR-156/S1}
- **GIVEN** a fixture package whose `CHANGELOG.md` holds a `<package>/*` entry added by commit C, which dropped rows R1 and R2, and a later commit dropping row R3
- **WHEN** `mix gatehouse.api` runs
- **THEN** it passes R1 and R2, fails on R3 and names it

#### Scenario: the wildcard's own commit {#platform/FR-156/S2}
- **GIVEN** the fixture package at commit C
- **WHEN** `mix gatehouse.api` runs
- **THEN** it passes
