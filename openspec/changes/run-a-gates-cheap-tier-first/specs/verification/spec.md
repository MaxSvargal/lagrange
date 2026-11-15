## MODIFIED Requirements

### Requirement: `verification/FR-044` — one precommit run reports every failure

`mix precommit` SHALL run every step of the `precommit` gate list, in
order, and SHALL report every failing step in one run, except that a
failing step of the cheap tier SHALL hold back the steps of the other
tiers (`testing/FR-1292`). A step SHALL be skipped only when a step it
declares as its prerequisite failed, or when a cheap step failed, and the
report SHALL name the skipped step and that prerequisite or those cheap
steps. The run SHALL end with a table of every step with its result and
wall-clock seconds, and SHALL exit non-zero when any step failed or was
skipped.

#### Scenario: two independent failures in one run {#verification/FR-044/S1}
- **WHEN** a diff breaks both the studio-surface ceiling and the gettext extraction
- **THEN** one `mix precommit` run reports both failures and exits non-zero

#### Scenario: a failed prerequisite skips its dependents {#verification/FR-044/S2}
- **WHEN** `compile --warnings-as-errors` fails
- **THEN** every step that declares compile as a prerequisite is reported as skipped, naming compile

#### Scenario: a cheap red skips the other tiers {#verification/FR-044/S3}
- **WHEN** a diff leaves a file unformatted and breaks the gettext extraction
- **THEN** one `mix precommit` run reports the `format` failure, reports `gettext` as skipped naming `format`, and exits non-zero
