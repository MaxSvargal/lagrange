## ADDED Requirements

### Requirement: `verification/FR-1374` - every journal record names its artifact and its undo

Every event the journal holds SHALL carry the keys `artifact` and `undo`, null when the writer names none. An artifact SHALL be a path with an optional `#anchor` or `stream:<row id>`, at most 200 bytes and without whitespace; an undo SHALL be a key of at most 80 bytes without whitespace. A value outside these bounds SHALL refuse the event as text in `data` does.

#### Scenario: an event with both {#verification/FR-1374/S1}
- **GIVEN** a checkout
- **WHEN** an event is appended with artifact `docs/x.md#L3` and undo `revert:abc1234`
- **THEN** the read event holds both values

#### Scenario: an event with neither {#verification/FR-1374/S2}
- **GIVEN** a checkout
- **WHEN** an event is appended without an artifact or an undo
- **THEN** its line holds `"artifact":null` and `"undo":null`

#### Scenario: a malformed artifact {#verification/FR-1374/S3}
- **GIVEN** a checkout
- **WHEN** an event is appended with an artifact holding a space, or an undo of 81 bytes
- **THEN** nothing is written and the writer gets an error naming the key

### Requirement: `verification/FR-1375` - decisions and measurements are journal records

`mix gatehouse.journal import` SHALL append one `decision` event per row of a given decision log and one `measurement` event per table row of a given measurements file, each with its artifact the file and line, its undo the row's undo column as a key (`none` for a measurement), and no text from the row. A row already imported SHALL append nothing; an edited row SHALL append a new event.

#### Scenario: a decision row {#verification/FR-1375/S1}
- **GIVEN** a decision log whose row 2 names session `orchestrator`, evidence holding `abc1234` and undo `revert the approval commit`
- **WHEN** the import runs
- **THEN** one `decision` event holds actor `orchestrator`, sha `abc1234`, undo `revert_the_approval_commit` and artifact `PATH#L2`, and no column's text

#### Scenario: an import run twice {#verification/FR-1375/S2}
- **GIVEN** the log of S1 already imported
- **WHEN** the import runs again
- **THEN** no event is appended

#### Scenario: a measurement row {#verification/FR-1375/S3}
- **GIVEN** a measurements file with a header row and two table rows
- **WHEN** the import runs
- **THEN** two `measurement` events are appended, each with artifact the file and its line and undo `none`

### Requirement: `verification/FR-1376` - one reader answers who, what, when, sha, artifact and undo

`mix gatehouse.journal` SHALL print each record of the journal as one line with who, what, when, sha, artifact and undo, oldest first, filtered by `--kind`, `--change` and `--since`, and SHALL print the same records as JSON with `--json`.

#### Scenario: filtered lines {#verification/FR-1376/S1}
- **GIVEN** a journal with a `decision` event, a `hold` event of change `a` and a `hold` event of change `b`
- **WHEN** `mix gatehouse.journal --kind hold --change a` runs
- **THEN** it prints only the hold of `a`, with its actor, kind, time, sha, artifact and undo

#### Scenario: JSON {#verification/FR-1376/S2}
- **GIVEN** the journal of S1
- **WHEN** `mix gatehouse.journal --json` runs
- **THEN** it prints a JSON list of three records, each with the keys `who`, `what`, `at`, `sha`, `artifact` and `undo`

### Requirement: `verification/FR-1377` - every stop names its cause in one vocabulary

Every hold, park, red and overload record SHALL carry `cause`, a key, and `class`, one of `code`, `base`, `host`, `person` and `dependency`, with the envelope's `sha` and its log as `artifact`. The platform SHALL map each cause of its existing vocabularies (verdict classes, red causes, park causes and hold targets) to one class, and SHALL record an unknown cause with class null.

#### Scenario: the class set is closed {#verification/FR-1377/S1}
- **GIVEN** any vocabulary and any cause key
- **WHEN** its class is computed
- **THEN** the class is one of the five or null

#### Scenario: the same fact, the same class {#verification/FR-1377/S2}
- **GIVEN** a reactor class `load`, a red cause `overload` and a park cause `machine`
- **WHEN** their classes are computed
- **THEN** each is `host`

#### Scenario: an unknown cause {#verification/FR-1377/S3}
- **GIVEN** a hold on target `vacation:x`
- **WHEN** its cause fields are built
- **THEN** they hold cause `vacation` and class null
