## ADDED Requirements

### Requirement: `coding-loop/FR-12418` - the inbox command reads the open changes and the store alone

`mix lagrange.loop inbox` SHALL take its approval rows from the files of the open changes in the checkout it runs in: each
planned draft the whole roadmap calls `awaiting_approval`, with the same addressee. It SHALL read no archived change and no
living spec, SHALL move no checkout and SHALL end no run. It SHALL read the addressees of all asks in one query. The scan
of the modules a tree defines SHALL be kept by each file's content, so that a checkout whose content was scanned before
reads no source file.

#### Scenario: the drafts are those of the roadmap {#coding-loop/FR-12418/S1}
- **GIVEN** planned drafts `a` and `b`, `b` with `blast_radius: critical`, an approved change, a deferred draft, a draft with no design, an archived change and a living spec
- **WHEN** the inbox reads the drafts
- **THEN** it gives `a` and `b` as the whole roadmap does, with the same reasons for the person, and reads no file of the archive or of `openspec/specs`

#### Scenario: the command changes nothing {#coding-loop/FR-12418/S2}
- **GIVEN** a planned draft and a waiting run on a task the picker skips
- **WHEN** `mix lagrange.loop inbox` runs
- **THEN** it lists the draft and the ask, the run still waits, and the repository has no new worktree

#### Scenario: many asks take one query {#coding-loop/FR-12418/S3}
- **GIVEN** two waiting runs, one of them escalated to the person
- **WHEN** their addressees are read
- **THEN** one query gives `orchestrator` and `person`

#### Scenario: a second checkout scans nothing {#coding-loop/FR-12418/S4}
- **GIVEN** two checkouts with the same sources, the first of which was scanned
- **WHEN** a dependency of the second is judged
- **THEN** the verdict is the same and no source file is read

## MODIFIED Requirements

### Requirement: `coding-loop/FR-248` - an ask the picker now skips is withdrawn

The loop SHALL withdraw a waiting run whose task is open and the task
picker of `coding-loop/FR-235` now skips, at each watch tick.
`mix lagrange.loop status` and `mix lagrange.loop inbox` SHALL withdraw
nothing. A withdrawn run
SHALL end with the ask `withdrawn: REASON`, REASON being the picker's skip
reason, SHALL leave the inbox, and SHALL be recorded as a `skipped` event
with that reason, so `status` lists it under "Skipped:". A
waiting run whose task the picker would run SHALL stay waiting. The task
stays open in `tasks.md`, and the next loop of its change SHALL pick it
once the reason clears.

#### Scenario: an ask on an attended task is withdrawn {#coding-loop/FR-248/S1}
- **GIVEN** change `c` with tasks 1.1 `(attended, {person: machine})` and 1.2 plain, and a waiting run with an ask for each
- **WHEN** the waiting runs are checked
- **THEN** run 1.1 ends with the ask `withdrawn: attended: ...`, run 1.2 stays waiting, the inbox lists only 1.2's ask, `status` lists `c 1.1: attended` under "Skipped:", and a second check withdraws nothing

#### Scenario: an ask waiting on an unlanded change is withdrawn and picked again {#coding-loop/FR-248/S2}
- **GIVEN** task 1.1 "After `x` lands, ..." with a waiting run, and `openspec/changes/x` exists
- **WHEN** the waiting runs are checked, and later `x` is archived
- **THEN** the run ends with the ask `withdrawn: waits for x to land ...` and leaves the inbox, and after the archive the picker picks 1.1

#### Scenario: the watch's tick withdraws {#coding-loop/FR-248/S3}
- **GIVEN** an attended task with a waiting run
- **WHEN** the watch reads the base
- **THEN** the run ends withdrawn and the inbox lists no ask
