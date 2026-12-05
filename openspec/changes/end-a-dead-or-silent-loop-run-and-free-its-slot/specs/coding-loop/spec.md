## ADDED Requirements

### Requirement: `coding-loop/FR-1992` - a run whose owner is gone frees its slot in one tick

At each tick the watch SHALL end a live loop whose recorded unit is not active, or whose recorded process is gone, as `coding-loop/FR-301` ends an orphan: `failed`, with its `finished_at` and an `orphaned` event. In the same tick its open task run SHALL keep its tree under the run's ref and park on the orphan ask of `coding-loop/FR-381`, and its slot SHALL go back to the pool, so the slot line of `coding-loop/FR-588` counts it as no holder.

#### Scenario: a slot holder whose unit stopped {#coding-loop/FR-1992/S1}
- **GIVEN** a live loop holding the one slot of its pool, whose unit is not active, with an open task run and an uncommitted file in the slot
- **WHEN** the watch ticks
- **THEN** the loop ends failed with `finished_at` and an `orphaned` event, the run waits with the file kept under its ref, the slot has no owner, and the pool counts one free slot and no running holder

### Requirement: `coding-loop/FR-1993` - the load hold excuses a silent run only up to the silence bound

A live run unit whose control group holds no process but the VM's, and whose loop recorded nothing for longer than both `limit_wait` and `silent_stop_after` seconds, SHALL be stopped as `coding-loop/FR-1963` stops a silent run while a `load:` hold stands. Its `unit_stopped` event SHALL name the silence bound, and its loop SHALL end failed with an `orphaned` event. A wait on the usage limit whose `limit_until` is ahead SHALL still excuse it. `silent_stop_after:` SHALL default to four times `limit_wait`, and `false` SHALL turn the bound off.

#### Scenario: a silent run under the load hold ends past the bound {#coding-loop/FR-1993/S1}
- **GIVEN** a live run unit holding a slot, its loop silent past `limit_wait` and `silent_stop_after`, no agent process, and an active `load:` hold
- **WHEN** the watch ticks in the unit start mode
- **THEN** the unit is stopped, `unit_stopped` names the silence bound and the load hold, the loop ends failed with an `orphaned` event, its run waits and its slot is free

#### Scenario: inside the bound the load hold still excuses it {#coding-loop/FR-1993/S2}
- **GIVEN** the same run with `silent_stop_after: 3600`
- **WHEN** the watch ticks in the unit start mode
- **THEN** the unit is not stopped, the loop stays live and no `run_ended` item opens

#### Scenario: the bound derives from `limit_wait` {#coding-loop/FR-1993/S3}
- **GIVEN** `silent_stop_after` unset with `limit_wait` 1800 and 600, set to 900, and `false`
- **WHEN** the bound is read
- **THEN** it is 7200, 2400, 900 and none

### Requirement: `coding-loop/FR-2046` - each run the watch ends alerts the orchestrator

Each loop the watch ends by `coding-loop/FR-301`, `coding-loop/FR-1963` or `coding-loop/FR-1993` SHALL open one orchestrator item of kind `run_ended`, keyed `run_ended:<loop id>`. The item SHALL name the run's short id and the reason (the unit not active, the process gone, the key lapsed, or the silence), say that its work is kept under the run's ref, and name `mix lagrange.loop log <run>` as evidence.

#### Scenario: one item per ended run {#coding-loop/FR-2046/S1}
- **GIVEN** a live loop whose unit `lagrange-loop-<id>` is not active
- **WHEN** the watch ticks twice
- **THEN** one open `run_ended` item exists for the orchestrator, keyed `run_ended:<loop id>`, naming `run <id>`, `lagrange-loop-<id> is not active` and that its work is kept

### Requirement: `coding-loop/FR-2047` - a slot that is no git worktree is set aside, never stops the watch

When the watch gives a slot back to its pool and the slot's directory is not a git worktree (it has no `.git`), the watch SHALL move the directory aside within the pool directory, keeping its files, SHALL free the slot, SHALL record a `slot_broken` event and SHALL open one orchestrator item of kind `slot_broken` naming the slot and where its files are kept. A slot whose return raises SHALL be set aside the same way. The watch SHALL go on with the other slots in the same tick, so one bad slot never stops the loop service.

#### Scenario: a half-removed slot beside a good one {#coding-loop/FR-2047/S1}
- **GIVEN** a pool of two slots: one held by a loop parked on an ask whose directory holds files and `_build` but no `.git`, and one held by an ended loop that is a git worktree
- **WHEN** the watch ticks
- **THEN** the first directory is moved aside with its files, both slots have no owner, the pool counts two free slots, and one `slot_broken` item names the slot as no git worktree and the place its files are kept
