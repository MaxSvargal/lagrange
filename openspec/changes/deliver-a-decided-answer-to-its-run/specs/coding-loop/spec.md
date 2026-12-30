## ADDED Requirements

### Requirement: `coding-loop/FR-1509` - A decided ask reaches its run

A `run` SHALL deliver the recorded answer of each waiting run it would hold a change on, the way a
watch tick does, before it holds; it SHALL hold a change only on a waiting run with no recorded
answer.

#### Scenario: A run resumes a decided ask {#coding-loop/FR-1509/S1}

- **WHEN** a task's run waits on an ask whose answer is recorded and `run CHANGE --from LOOP` starts with no watch running
- **THEN** the waiting run receives the answer and resumes, and no `held ... waits on` event is recorded for it

#### Scenario: An unanswered ask still holds {#coding-loop/FR-1509/S2}

- **WHEN** a task's run waits on an ask with no recorded answer
- **THEN** `run` records `held` with `waits on` that run and starts no other task of the change

### Requirement: `coding-loop/FR-1510` - A memory hold names its cause

When a step is held over its memory baseline, the hold's finding and the ask built from it SHALL
lead with the peak against the baseline and its fix; the step's report-only findings SHALL follow
under their own heading and SHALL NOT become the ask's text.

#### Scenario: A memory overrun with report findings {#coding-loop/FR-1510/S1}

- **WHEN** a step with report-only findings peaks over its memory baseline
- **THEN** the ask starts with "peaked at" and `mix gatehouse.memory --write`, and contains no report-only finding before it

### Requirement: `coding-loop/FR-1511` - A seat wait parks, it does not end the loop

A loop whose gate wait for the heavy seat runs out SHALL park as `waiting` on the seat with an
orchestrator item, and the next watch tick or `run --from` of the loop SHALL resume its gate; the
loop SHALL NOT end with exit 75.

#### Scenario: The heavy seat is held past the wait {#coding-loop/FR-1511/S1}

- **WHEN** another run holds the heavy seat past the loop's heavy wait
- **THEN** the loop records `waiting` on `heavy_run`, opens an orchestrator item, keeps its slot, and a later `run --from` resumes the gate

### Requirement: `coding-loop/FR-1541` - A rerun of a parked finish lands its work

A `run CHANGE --from LOOP` of a loop that ended `finish_parked` SHALL run the finish of the work
its branch holds and SHALL end `converged` only after that work lands or parks again.

#### Scenario: A parked finish is rerun {#coding-loop/FR-1541/S1}

- **WHEN** a loop ended `finish_parked` with every task ticked and `run CHANGE --from LOOP` starts
- **THEN** the run merges the base, runs the landing gates and lands the branch, or records `finish_parked` again; it records no `converged` with the branch unlanded

### Requirement: `coding-loop/FR-1542` - Generated files never park a finish

When the finish's merge of the base conflicts only in files the gates generate
(`openspec/changes/archive/INDEX.tsv`, `openspec/specs/obligations.lock`), the finish SHALL
regenerate them with their writers and continue, without a repair turn.

#### Scenario: Two archives land on one base {#coding-loop/FR-1542/S1}

- **WHEN** the base gained an archive row after the branch archived its change
- **THEN** the finish regenerates the archive index, records no `land_conflict`, and the landing prepush runs

### Requirement: `coding-loop/FR-1543` - The finish rehearses a stale tree again

After the finish merges its base, when the change's rehearsal record names another tree of
`packages/lagrange_loop/lib`, the finish SHALL rehearse the change again on the loop host and
commit the record before the landing prepush.

#### Scenario: The base changes the loop's code {#coding-loop/FR-1543/S1}

- **WHEN** the merged base changes `packages/lagrange_loop/lib` and the change carries a rehearsal record
- **THEN** the finish writes a fresh rehearsal record and the landing prepush passes `loop.rehearsal`

### Requirement: `coding-loop/FR-1544` - An empty repair is not a repair

A landing repair turn (a repair of the landing's merge conflict, landing gate or review
findings) whose commit changes no file SHALL count as a failed repair round, and the next
round's ask SHALL name the empty commit. A repair of the finish gate keeps its own rule.

#### Scenario: A repair commits nothing {#coding-loop/FR-1544/S1}

- **WHEN** a landing repair turn ends with a commit that changes no file
- **THEN** the round is recorded as failed, and the next ask names the empty commit and the finding it left

## MODIFIED Requirements

### Requirement: `coding-loop/FR-012` — the machine's limits hold the next turn, never the current one

`mix lagrange.loop limits` SHALL show and set the most loops the watch
runs at once on the machine; an unset limit SHALL show the default of
`coding-loop/FR-321`, marked as a default. The loop SHALL start a coder
turn only when the `lanes:` of its host or account leave room
(`coding-loop/FR-140`), and otherwise wait, marked in `status` with what
holds it. Neither limit SHALL cut short a turn in progress. A loop's wait for a
turn slot or a gate check's wait for a heavy-run slot (`testing/FR-935`)
SHALL last at most 60 minutes. When a turn slot wait runs out the loop
SHALL record the wait as a run event naming what held it, keep its
branch, and exit with status 75, and its unit (`coding-loop/FR-262`)
SHALL start it again from that branch. When a gate check's heavy-run
wait runs out, the check's own run SHALL exit 75 as before, and the loop
SHALL record the wait as a run event naming what held it, keep its
branch and park `waiting` on the seat (`coding-loop/FR-1511`).

#### Scenario: one turn at a time {#coding-loop/FR-012/S1}
- **GIVEN** `lanes:` set to 1, and two loops on two changes
- **WHEN** both have an open task
- **THEN** one coder turn runs, the other loop's `status` names the lanes, and its turn starts when the first turn ends

#### Scenario: a turn in progress {#coding-loop/FR-012/S3}
- **GIVEN** two coder turns running and `lanes:` set to 2
- **WHEN** a person lowers `lanes:` to 1
- **THEN** both turns and their checks complete, and the next turn starts only when one turn is left running

#### Scenario: a wait that runs out exits 75 {#coding-loop/FR-012/S4}
- **GIVEN** a loop waiting for a turn slot, another for a heavy-run slot and another for a gate check, each held past the bound by a controlled clock
- **WHEN** the bound runs out
- **THEN** each records one event naming what held it and keeps its branch; the turn slot's loop and the heavy-run slot's run exit 75, and the gate check's loop parks `waiting` on `heavy_run` instead of exiting; a wait released before the bound continues the loop
