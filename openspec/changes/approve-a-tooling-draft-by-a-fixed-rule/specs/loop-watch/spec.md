## ADDED Requirements

### Requirement: `coding-loop/FR-593` - each open draft is a trigger of the steward's pass

Each steward pass SHALL add to its triggers one `draft` row for each open
change of the repository whose status is `draft`, with the change's name
and an id made of the name and a hash of the change directory's files. The
row SHALL NOT be written to the verdict stream. An edit of any file of the
change SHALL give a new id; an unedited draft SHALL keep its id, so an
action done or escalated on it is not taken again.

#### Scenario: one row per draft, a new one after an edit {#coding-loop/FR-593/S1}
- **GIVEN** a repository with draft `d` that passes the rule of `coding-loop/FR-594`, approved change `a`, a policy entry for `approve` with `trigger: [row: "draft"]`, and a recording actions module that approves nothing
- **WHEN** the pass runs twice, then `d`'s `tasks.md` is edited and it runs again
- **THEN** the first pass calls `approve` once, naming `d`, and never `a`, the second calls it not at all, and the third calls it once naming `d` with a new row id

#### Scenario: the stream is not written {#coding-loop/FR-593/S2}
- **GIVEN** the repository of S1 and its verdict stream
- **WHEN** the pass runs
- **THEN** the stream holds no `draft` row

### Requirement: `coding-loop/FR-594` - a fixed rule approves a process draft or sends it to the orchestrator with the reason

On a `draft` row, the `approve` action's precondition SHALL apply four
tests in this order and stop at the first that fails: the change's level
is `process`; `Gatehouse.OpenSpec.Approve` in check mode holds it
approvable; the `## Open Questions` sections of its `design.md` and
`proposal.md` are absent, empty, or say only `None.`; and no other open
change duplicates it, meaning the graph check holds no `overlap` finding
and no other open change's term score with the draft's text as the query
reaches the entry's `duplicate_ratio` (default 0.6) of the draft's own
score. When all four hold, the steward SHALL approve the draft with the
trailers `Acted-By: steward` and `Approval-Rule: tooling-draft`. When one
fails, it SHALL add one digest entry for the row naming the test, its
reason and, for a duplicate, the other change, and SHALL NOT approve it or
escalate the same row again.

#### Scenario: a process draft that passes is approved {#coding-loop/FR-594/S1}
- **GIVEN** draft `t` of level `process` that `Approve` in check mode approves, whose design says `None.` under `## Open Questions`, with no other open change near it
- **WHEN** the steward's pass runs with the entry `approve` on `draft` rows
- **THEN** `t` is approved by one commit carrying `Acted-By: steward` and `Approval-Rule: tooling-draft`

#### Scenario: each failing test is named {#coding-loop/FR-594/S2}
- **GIVEN** draft `p` of level `platform`, draft `q` whose design lists a question under `## Open Questions`, and draft `r` whose proposal repeats the Why and requirement headings of open change `o`
- **WHEN** the steward's pass runs twice
- **THEN** none is approved, the digest holds three entries, one naming `level` for `p`, one naming `questions` for `q`, and one naming `duplicate` and `o` for `r`, and the second pass adds none

#### Scenario: a refused check carries Approve's reason {#coding-loop/FR-594/S3}
- **GIVEN** draft `v` of level `process` that fails strict validation
- **WHEN** the steward's pass runs
- **THEN** `v` is not approved, and the digest entry names the test `check` and the `openspec validate --strict` reason `Approve` gives, with no retry on the next pass
