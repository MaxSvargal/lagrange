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
