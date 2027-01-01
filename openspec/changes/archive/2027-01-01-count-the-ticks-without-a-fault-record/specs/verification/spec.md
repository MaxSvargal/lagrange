## ADDED Requirements

### Requirement: `verification/FR-12284` - the ticked tasks without a fault record stay under a ceiling

When `openspec: [unrecorded_ceiling:]` names a file, the `task_ledger` step SHALL count the ticked tasks of every `tasks.md` under the changes, the archive included, that hold neither a line starting with `Fault-injection:` nor a no-behavior marker with a reason. A count above the integer in the file, a missing file reading 0, SHALL be a finding of the step that names both numbers, the file and up to ten of the tasks, those in files the diff touches first; it blocks as the step's other findings do. Every reader of the no-behavior marker SHALL also accept each word `openspec: [no_behavior:]` lists, beside the forms of `spec-process/FR-006`.

#### Scenario: a product's own word {#verification/FR-12284/S1}
- **GIVEN** `no_behavior: ["sans effet"]`
- **WHEN** a ticked task holds `{sans effet: docs only}` and no note
- **THEN** the ledger has no finding for it, and has one when the reason is empty or the setting is absent

#### Scenario: over the ceiling {#verification/FR-12284/S2}
- **GIVEN** a file that holds 2 and an archive with two ticked tasks without a record
- **WHEN** an agent's diff ticks a third one
- **THEN** the step blocks and names 3, 2, the file and that task first

#### Scenario: no ceiling {#verification/FR-12284/S3}
- **WHEN** `unrecorded_ceiling:` is absent
- **THEN** the step counts nothing
