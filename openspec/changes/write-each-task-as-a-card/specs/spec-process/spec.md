## ADDED Requirements

### Requirement: `spec-process/FR-003` - each open task carries a card of its writes, reads, edges, proofs and size

Each open task of a change SHALL carry the markers `{writes: ...}` (the files or resources it changes, a file that does
not exist on the base written `new:PATH`), `{reads: ...}`, `{after: ...}` (each task it builds on, `ID` in its change
or `CHANGE#ID` in another, or `none`), `{proves: ...}` (the scenario ids it makes pass, or `none` with a
`{no-behavior: REASON}`) and `{tokens: N}`. `Gatehouse.OpenSpec.Card.lint/2` SHALL return one finding per task and
field naming the task, the field and the fault: a field missing; a write path that does not exist on the base and is
not `new:`; an `after` naming no task; a cycle of `after` edges, across changes, named as its path; a `proves` id that
is no scenario of the change's delta or of `openspec/specs`; tokens over `task_share` of `session_tokens`.

#### Scenario: a complete card has no finding {#spec-process/FR-003/S1}
- **GIVEN** a task `1.1` with `{writes: lib/a.ex new:lib/b.ex}`, `{reads: lib/c.ex}`, `{after: none}`, `{proves: x/FR-1/S1}` and `{tokens: 30000}`, where `lib/a.ex` and `lib/c.ex` exist and the delta holds `x/FR-1/S1`
- **WHEN** the card lint runs
- **THEN** it returns no finding

#### Scenario: a missing field and an unknown path are named {#spec-process/FR-003/S2}
- **GIVEN** the task of S1 without `{reads:}` and with `{writes: lib/typo.ex}`, which does not exist
- **WHEN** the card lint runs
- **THEN** it returns two findings for `1.1`: `reads` missing, and `lib/typo.ex` neither on the base nor `new:`

#### Scenario: a cycle across changes is named {#spec-process/FR-003/S3}
- **GIVEN** task `1.1` of `a` with `{after: b#2.1}` and task `2.1` of `b` with `{after: a#1.1}`
- **WHEN** the card lint runs over both
- **THEN** it returns one finding naming the cycle `a#1.1 -> b#2.1 -> a#1.1`

#### Scenario: a task larger than a turn is named {#spec-process/FR-003/S4}
- **GIVEN** `session_tokens` 200000, `task_share` 0.5 and a task with `{tokens: 150000}`
- **WHEN** the card lint runs
- **THEN** it returns one finding naming the task, 150000 and the bound 100000

### Requirement: `spec-process/FR-004` - the plan run fills a missing card field from the tree and marks it

The plan run (`coding-loop/FR-017`) SHALL fill each card field of `spec-process/FR-003` a task lacks and the tree can
tell: `writes` from the paths the task names and the modules it names resolved to their files; `reads` from the
modules those files alias that the task does not write; `after` from each earlier task, in any open change, that
writes a path this task writes or reads; `proves` from the scenario ids its text names; `tokens` from the estimate of
`estimate-a-task-from-similar-finished-tasks`. It SHALL write each filled field into `tasks.md` and add
`{filled: FIELD ...}` naming them. It SHALL NOT change a field a task already carries without `filled`. A field it
cannot fill SHALL stay missing for the lint to name.

#### Scenario: a task gets its writes and proofs {#spec-process/FR-004/S1}
- **GIVEN** an open task whose text names `lib/a.ex` and `x/FR-1/S1` and carries only `{tokens: 20000}`
- **WHEN** the plan run fills the cards
- **THEN** the task carries `{writes: lib/a.ex}`, `{proves: x/FR-1/S1}` and `{filled: writes reads after proves}`, and `{tokens: 20000}` is unchanged

#### Scenario: a person's field is kept {#spec-process/FR-004/S2}
- **GIVEN** the task of S1 with `{writes: lib/z.ex}` written by a person
- **WHEN** the plan run fills the cards
- **THEN** `{writes: lib/z.ex}` is unchanged and `filled` does not name `writes`

#### Scenario: a shared write becomes an edge {#spec-process/FR-004/S3}
- **GIVEN** task `1.1` writing `lib/a.ex` and task `1.2` whose text names `lib/a.ex`, neither with `{after:}`
- **WHEN** the plan run fills the cards
- **THEN** task `1.2` carries `{after: 1.1}` and `filled` names `after`
