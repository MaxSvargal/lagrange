## ADDED Requirements

### Requirement: `coding-loop/FR-238` - status shows a red main when the mirror records one

`mix lagrange.loop status` SHALL, when the repository's `origin` is an existing local directory holding `lagrange-green-failed`, show a line `Red main: <sha> <log path or reason>` from that file before the runs, and `status --json` SHALL carry the same text as `red_main`. It SHALL show nothing when there is no such file or `origin` is not a local directory.

#### Scenario: a marker in the mirror shows the sha and the log path {#coding-loop/FR-238/S1}
- **GIVEN** a checkout whose `origin` is a directory holding `lagrange-green-failed` with a sha and a log path
- **WHEN** `status` is reported
- **THEN** the report and the JSON carry the sha and the log path on a `Red main:` line

#### Scenario: no marker shows nothing {#coding-loop/FR-238/S2}
- **GIVEN** a checkout whose `origin` is a directory without the file, and another with no origin
- **WHEN** `status` is reported
- **THEN** neither report has a `Red main:` line
