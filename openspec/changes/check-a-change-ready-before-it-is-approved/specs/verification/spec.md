## ADDED Requirements

### Requirement: `verification/FR-9123` - one command reports whether a change is ready and fixes what is mechanical

`mix openspec.ready CHANGE...` SHALL run, in one process and for each named change: `openspec validate CHANGE
--strict`, the id check of `mix gatehouse.openspec.ids` over the change's ids, the `openspec.check` findings on the
change's files, the readiness read of `verification/FR-1178`, the card lint of `spec-process/FR-003`, and coverage:
each ADDED or MODIFIED requirement has at least one scenario, and each scenario is named by the `proves` of at least
one task of the change. It SHALL print one line per finding with its check, file, line and fault, mark each `error`
or `note`, and exit 0 only when no `error` is left. A finding on another change SHALL be printed as `base:` and SHALL
not count. With `--fix` it SHALL first re-take each colliding or unreserved id through `id_next` and rewrite it in
the change's files, write the requirement header dash in the house form, and correct header levels and scenario
bullets, then run the checks and print each fix it made.

#### Scenario: a ready change passes {#verification/FR-9123/S1}
- **GIVEN** a draft that validates, holds reserved ids, has one requirement with one scenario and one task with a complete card proving it
- **WHEN** `mix openspec.ready` runs on it
- **THEN** it prints no `error` and exits 0

#### Scenario: an unproved scenario and a bad card fail {#verification/FR-9123/S2}
- **GIVEN** the draft of S1 with a second scenario no task proves and a task without `{reads:}`
- **WHEN** `mix openspec.ready` runs on it
- **THEN** it prints two `error` lines, one naming the scenario id and one naming the task and `reads`, and exits 1

#### Scenario: fix re-takes a colliding id {#verification/FR-9123/S3}
- **GIVEN** the draft of S1 whose requirement id another change already holds
- **WHEN** `mix openspec.ready --fix` runs on it
- **THEN** the requirement and its scenario ids carry the id `id_next` printed in every file of the change, the fix is printed, and the run exits 0

#### Scenario: another change's fault does not count {#verification/FR-9123/S4}
- **GIVEN** the draft of S1 and another open change whose delta does not validate
- **WHEN** `mix openspec.ready` runs on the draft
- **THEN** the other change's fault is printed as `base:` and the run exits 0

### Requirement: `verification/FR-9124` - approval refuses a change that is not ready

`mix gatehouse.openspec.approve`, with or without `--check` and `--by`, SHALL refuse a change for which the report of
`verification/FR-9123` holds an `error`, with `approve.not_ready` and each error line, and SHALL approve the other
named changes as before. A note (a wait on another change, an open dependency) SHALL not refuse.

#### Scenario: a not-ready change is refused and another approved {#verification/FR-9124/S1}
- **GIVEN** the drafts of `verification/FR-9123/S1` and `verification/FR-9123/S2`
- **WHEN** a person runs `mix gatehouse.openspec.approve` on both
- **THEN** the first is approved, the second keeps `status: draft` and the output names `approve.not_ready` with its two errors

#### Scenario: a wait does not refuse {#verification/FR-9124/S2}
- **GIVEN** the draft of `verification/FR-9123/S1` with `depends_on` naming an open approved change
- **WHEN** `mix gatehouse.openspec.approve --check` runs on it
- **THEN** it would be approved and the wait is printed as a note
