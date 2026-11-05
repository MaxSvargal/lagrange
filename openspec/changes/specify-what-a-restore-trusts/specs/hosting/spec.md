## ADDED Requirements

### Requirement: `hosting/FR-003` — a capture completes only with its size and digest

A capture of a hosted application's store SHALL be recorded as completed
only after the dump finished, was written in full and renamed into place,
with its size and SHA-256 on the record. A capture that cannot finish SHALL
be recorded as failed with the reason, and SHALL leave no file behind.

#### Scenario: a capture completes {#hosting/FR-003/S1}
- **WHEN** a store is captured
- **THEN** the record is completed, its size and SHA-256 match the file, and no partial file remains

#### Scenario: a capture fails {#hosting/FR-003/S2}
- **WHEN** a capture cannot reach the store
- **THEN** the call fails naming the record and the reason, the record is failed, and there is no file

### Requirement: `hosting/FR-004` — a restore overwrites a store only from a completed capture that still matches

A restore SHALL take a capture of the store as it stands before it writes,
so the restore itself can be undone, and SHALL then make the store what
the capture holds, dropping what was created after it. A restore from a
capture that is not completed, or whose file is gone or no longer matches
the recorded digest, SHALL be refused before anything is written.

#### Scenario: a restore puts the data back {#hosting/FR-004/S1}
- **WHEN** a store with a table created after a completed capture is restored from it
- **THEN** the store holds exactly what was captured, and a completed pre-restore capture is returned

#### Scenario: a restore is undone {#hosting/FR-004/S2}
- **WHEN** the store is restored from the pre-restore capture a restore returned
- **THEN** the store is as it was before the first restore

#### Scenario: an incomplete capture {#hosting/FR-004/S3}
- **WHEN** a restore names a capture still capturing, or one that failed
- **THEN** it is refused naming the capture and its state, and the store is unchanged

#### Scenario: a file that changed or is gone {#hosting/FR-004/S4}
- **WHEN** a restore names a completed capture whose file no longer matches its digest, or is gone
- **THEN** it is refused before anything is written, and the store is unchanged

### Requirement: `hosting/FR-005` — retention keeps the newest captures of each environment

Retention SHALL keep the newest configured number of completed captures
per environment and reap the older ones, deleting their files and marking
their records reaped rather than deleting them. It SHALL reap failed
captures and their partial files, and SHALL leave a capture that may still
be running.

#### Scenario: the newest are kept {#hosting/FR-005/S1}
- **WHEN** an environment holds more completed captures than the depth
- **THEN** the oldest beyond the depth are reaped, their files deleted and their records kept as reaped, and the rest are untouched

#### Scenario: per environment {#hosting/FR-005/S2}
- **WHEN** one environment holds many captures and another holds one
- **THEN** only the busy environment's oldest are reaped

#### Scenario: failed and running captures {#hosting/FR-005/S3}
- **WHEN** retention runs over a failed capture with a partial file and a capture started moments ago
- **THEN** the failed one and its partial file are reaped, and the running one is left capturing

### Requirement: `hosting/FR-006` — a publish migrates only after its snapshot completed

Before a publish applies any migration to a hosted application's store, it
SHALL capture the store. If that capture does not complete, the publish
SHALL stop before any migration, and its error SHALL say that no migration
was applied and name the failed capture.

#### Scenario: the snapshot fails {#hosting/FR-006/S1}
- **WHEN** a publish reaches its migration phase and the pre-migration capture fails
- **THEN** no migration is applied, the error names the capture, and the capture is recorded as failed for that deployment
