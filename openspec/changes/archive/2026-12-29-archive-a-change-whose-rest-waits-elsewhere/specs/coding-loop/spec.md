## ADDED Requirements

### Requirement: `coding-loop/FR-10298` - a change whose rest waits on another change moves it to a follow-up and is archived

When a change has at least one ticked task and every open task is either deferred by `{later: REASON}` (`verification/FR-9167`) or held by a waiting run whose `held` verdict names `change:X`, and at least one is held, the runner SHALL write a draft change `<change>-followup` (the next free name when it exists) holding the held task lines unchanged, with `depends_on` naming each holder, SHALL remove those lines from the change's `tasks.md`, commit both, withdraw the held runs and record a `followup` event (`coding-loop/FR-041`) naming the draft, the tasks and the holders, and SHALL then finish the change through the normal archive path (`coding-loop/FR-640`). A deferred task SHALL stay in the change. A change with an open task that is neither deferred nor held SHALL NOT be split.

#### Scenario: a held task moves and the change archives {#coding-loop/FR-10298/S1}
- **GIVEN** approved change c with task 1.1 ticked and task 1.2 open, held on `change:d`
- **WHEN** the runner runs c
- **THEN** draft `c-followup` holds task 1.2 and depends on d, c is archived without 1.2, and the held run is withdrawn

#### Scenario: only a change whose every open task waits elsewhere is split {#coding-loop/FR-10298/S2}
- **GIVEN** a ticked task and an open task that is neither deferred nor held, or no ticked task, or only deferred open tasks
- **WHEN** the runner reads the change
- **THEN** it moves no task

### Requirement: `coding-loop/FR-10299` - status lists the archive-ready changes and why each is not archived

`mix lagrange.loop status` SHALL print, under `Archive-ready:`, one line per open change whose every task is ticked or deferred, or whose open tasks `coding-loop/FR-10298` would move, naming the change and why it is not archived yet: its last finish event (`finish_parked` with its reason, `archive_refused`, `land_red` with its first finding, `rest_refused`, `harness_fault`, or `archived` with its commit and not landed), else that no finish has run.

#### Scenario: a stuck archive is visible {#coding-loop/FR-10299/S1}
- **GIVEN** change c with task 1.1 ticked and task 1.2 held on `change:d`
- **WHEN** status runs, and again after a `finish_parked` event of c
- **THEN** the line for c says no finish has run, then names `finish_parked` and its reason
