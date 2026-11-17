## ADDED Requirements

### Requirement: `gates/FR-023` - the measurements page keeps one line per heading within its row

`docs/agents/measurements.md` SHALL hold, under each heading, the newest
`MEASURED <date>` line only, and SHALL stay within its row of
`docs/agents/bytes.ceiling`. `mix gatehouse.measured HEADING DATE LINE`
SHALL write the full record under the same heading of
`docs/measurements/<year>.md` and replace the page's line for that
heading, and SHALL fail naming the heading when the page has none. A
record of a past month SHALL live only in the year file.

#### Scenario: a lane records a figure {#gates/FR-023/S1}
- **GIVEN** the page within its row and one line under a heading
- **WHEN** `mix gatehouse.measured HEADING 2026-11-16 LINE` runs
- **THEN** the year file gains the record, the page holds the new line in place of the old, and `mix docs.rules` reports no finding

#### Scenario: a page over its row {#gates/FR-023/S2}
- **GIVEN** a page of 19870 bytes and a row of 2676
- **WHEN** `mix docs.rules` runs
- **THEN** it reports the page, its bytes and its row, and names `mix gatehouse.measured`

#### Scenario: an unknown heading {#gates/FR-023/S3}
- **WHEN** the command names a heading the page lacks
- **THEN** it fails naming the heading and changes no file

### Requirement: `gates/FR-024` - a memory bound failure is confirmed alone before it fails the gate

A gate step whose peak memory passes its bound (`verification/FR-905`)
SHALL run once more with no other step of the gate running, and the gate
SHALL fail only when the second peak also passes the bound. The message
SHALL name both peaks, the baseline and the host load at each sample. A
step that passes its bound is not run again.

#### Scenario: a load artefact {#gates/FR-024/S1}
- **GIVEN** a step with a baseline of 17 MB whose first peak is 150 MB at load 40
- **WHEN** its second run peaks at 20 MB
- **THEN** the gate does not fail on memory, and the summary names both peaks and both loads

#### Scenario: a real growth {#gates/FR-024/S2}
- **GIVEN** the same step whose second peak is also 150 MB
- **WHEN** the gate decides
- **THEN** it fails naming the step, both peaks, the baseline and the loads

#### Scenario: a step within its bound {#gates/FR-024/S3}
- **WHEN** a step peaks at 30 MB against a baseline of 17 MB
- **THEN** it runs once
